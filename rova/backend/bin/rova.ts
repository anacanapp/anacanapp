import { App } from "aws-cdk-lib";
import { RovaStack } from "../lib/rova-stack.js";

const app = new App();
new RovaStack(app, "RovaStack", {
  env: {
    account: process.env.CDK_DEFAULT_ACCOUNT,
    region: process.env.ROVA_REGION || process.env.CDK_DEFAULT_REGION || "eu-central-1",
  },
  description: "Rova personal assistant backend",
});
