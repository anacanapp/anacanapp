import { CfnOutput, Duration, RemovalPolicy, SecretValue, Stack, type StackProps } from "aws-cdk-lib";
import * as cognito from "aws-cdk-lib/aws-cognito";
import * as dynamodb from "aws-cdk-lib/aws-dynamodb";
import * as events from "aws-cdk-lib/aws-events";
import * as targets from "aws-cdk-lib/aws-events-targets";
import * as iam from "aws-cdk-lib/aws-iam";
import * as kms from "aws-cdk-lib/aws-kms";
import * as lambda from "aws-cdk-lib/aws-lambda";
import { NodejsFunction, type NodejsFunctionProps, OutputFormat } from "aws-cdk-lib/aws-lambda-nodejs";
import * as logs from "aws-cdk-lib/aws-logs";
import * as secrets from "aws-cdk-lib/aws-secretsmanager";
import type { Construct } from "constructs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));

export class RovaStack extends Stack {
  constructor(scope: Construct, id: string, props?: StackProps) {
    super(scope, id, props);

    const table = new dynamodb.Table(this, "Data", {
      partitionKey: { name: "pk", type: dynamodb.AttributeType.STRING },
      sortKey: { name: "sk", type: dynamodb.AttributeType.STRING },
      billingMode: dynamodb.BillingMode.PAY_PER_REQUEST,
      timeToLiveAttribute: "expiresAt",
      pointInTimeRecoverySpecification: { pointInTimeRecoveryEnabled: true },
      encryption: dynamodb.TableEncryption.AWS_MANAGED,
      removalPolicy: RemovalPolicy.RETAIN,
    });

    const pool = new cognito.UserPool(this, "Users", {
      userPoolName: "rova-users",
      selfSignUpEnabled: true,
      signInAliases: { email: true },
      autoVerify: { email: true },
      standardAttributes: { email: { required: true, mutable: true } },
      passwordPolicy: { minLength: 8, requireLowercase: true, requireDigits: true, requireUppercase: false, requireSymbols: false },
      accountRecovery: cognito.AccountRecovery.EMAIL_ONLY,
      userVerification: {
        emailSubject: "Rova: təsdiq kodu",
        emailBody: "Rova hesabınız üçün təsdiq kodu: {####}",
        emailStyle: cognito.VerificationEmailStyle.CODE,
      },
      removalPolicy: RemovalPolicy.RETAIN,
    });
    const client = pool.addClient("App", {
      userPoolClientName: "rova-mobile",
      generateSecret: false,
      authFlows: { userPassword: true },
      preventUserExistenceErrors: true,
      accessTokenValidity: Duration.hours(1),
      idTokenValidity: Duration.hours(1),
      refreshTokenValidity: Duration.days(60),
    });

    // Created with a placeholder; put the real Anthropic API key in it after the first deploy.
    // Later deploys leave the stored value alone (the template value never changes).
    const aiKey = new secrets.Secret(this, "AnthropicKey", {
      secretName: "rova/anthropic-api-key",
      description: "Anthropic API key for Rova chat. Set it with scripts/set-anthropic-key.sh.",
      // A visible placeholder, not a secret: the API reports "AI not configured" until it is replaced.
      secretStringValue: SecretValue.unsafePlainText("REPLACE_ME"),
    });

    // Connected accounts. Both secrets are created with placeholders ("REPLACE_ME");
    // fill them as described in rova/README.md. Later deploys never overwrite them.
    const googleSecret = new secrets.Secret(this, "GoogleOAuth", {
      secretName: "rova/google-oauth",
      description: "Google OAuth client for Gmail: {client_id, client_secret}.",
      generateSecretString: {
        secretStringTemplate: JSON.stringify({ client_id: "REPLACE_ME", client_secret: "REPLACE_ME" }),
        generateStringKey: "_generated",
        excludePunctuation: true,
      },
    });
    const metaSecret = new secrets.Secret(this, "Meta", {
      secretName: "rova/meta",
      description: "Meta app for WhatsApp Business and Instagram messaging. verify_token is generated.",
      generateSecretString: {
        secretStringTemplate: JSON.stringify({
          app_secret: "REPLACE_ME",
          app_id: "REPLACE_ME",
          es_config_id: "REPLACE_ME",
          graph_version: "v23.0",
          whatsapp: { phone_number_id: "REPLACE_ME", access_token: "REPLACE_ME", owner_email: "REPLACE_ME" },
          instagram: [],
        }),
        generateStringKey: "verify_token",
        excludePunctuation: true,
        passwordLength: 40,
      },
    });
    // OAuth refresh tokens are encrypted with this key before they reach DynamoDB.
    const tokenKey = new kms.Key(this, "TokenKey", {
      description: "Rova: encrypts connected-account tokens",
      enableKeyRotation: true,
      removalPolicy: RemovalPolicy.RETAIN,
    });

    const common = (name: string): Partial<NodejsFunctionProps> => ({
      runtime: lambda.Runtime.NODEJS_22_X,
      architecture: lambda.Architecture.ARM_64,
      logGroup: new logs.LogGroup(this, `${name}Logs`, { retention: logs.RetentionDays.ONE_MONTH, removalPolicy: RemovalPolicy.DESTROY }),
      bundling: {
        format: OutputFormat.ESM,
        minify: true,
        sourceMap: false,
        target: "node22",
        banner: "import { createRequire } from 'module';const require = createRequire(import.meta.url);",
      },
    });
    const sharedEnv = {
      TABLE_NAME: table.tableName,
      ANTHROPIC_SECRET_ARN: aiKey.secretArn,
      GOOGLE_SECRET_ARN: googleSecret.secretArn,
      META_SECRET_ARN: metaSecret.secretArn,
      TOKEN_KEY_ARN: tokenKey.keyArn,
      AI_PROVIDER: this.node.tryGetContext("aiProvider") ?? "anthropic",
    };

    const worker = new NodejsFunction(this, "Worker", {
      ...common("Worker"),
      entry: path.join(here, "../lambda/worker.ts"),
      handler: "handler",
      memorySize: 512,
      timeout: Duration.minutes(5),
      retryAttempts: 0, // a failed run is picked up by the next scheduled one
      environment: sharedEnv,
    });
    new events.Rule(this, "GmailPoll", {
      schedule: events.Schedule.rate(Duration.minutes(5)),
      targets: [new targets.LambdaFunction(worker, { retryAttempts: 0 })],
    });

    const api = new NodejsFunction(this, "Api", {
      ...common("Api"),
      entry: path.join(here, "../lambda/handler.ts"),
      handler: "handler",
      memorySize: 1024,
      timeout: Duration.seconds(120),
      environment: {
        ...sharedEnv,
        USER_POOL_ID: pool.userPoolId,
        USER_POOL_CLIENT_ID: client.userPoolClientId,
        WORKER_FUNCTION: worker.functionName,
        CHAT_DAILY_LIMIT: "300",
      },
    });
    for (const fn of [api, worker]) {
      table.grantReadWriteData(fn);
      aiKey.grantRead(fn);
      googleSecret.grantRead(fn);
      metaSecret.grantRead(fn);
    }
    tokenKey.grantEncryptDecrypt(api);
    tokenKey.grantDecrypt(worker);
    worker.grantInvoke(api);
    api.addToRolePolicy(
      new iam.PolicyStatement({
        actions: ["cognito-idp:AdminDeleteUser", "cognito-idp:AdminGetUser"],
        resources: [pool.userPoolArn],
      }),
    );

    const url = api.addFunctionUrl({
      authType: lambda.FunctionUrlAuthType.NONE, // every route except /health checks the Cognito token itself
      cors: {
        allowedOrigins: ["*"],
        allowedMethods: [lambda.HttpMethod.ALL],
        allowedHeaders: ["authorization", "content-type"],
        maxAge: Duration.hours(1),
      },
    });

    new CfnOutput(this, "ApiUrl", { value: url.url });
    new CfnOutput(this, "Region", { value: this.region });
    new CfnOutput(this, "UserPoolId", { value: pool.userPoolId });
    new CfnOutput(this, "UserPoolClientId", { value: client.userPoolClientId });
    new CfnOutput(this, "AnthropicSecretName", { value: aiKey.secretName });
    new CfnOutput(this, "GoogleRedirectUri", { value: `${url.url}oauth/google/callback` });
    new CfnOutput(this, "MetaWebhookUrl", { value: `${url.url}webhooks/meta` });
  }
}
