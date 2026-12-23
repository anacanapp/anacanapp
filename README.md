# Anacan

Menstrual tsikl, hamiləlik və körpə baxımı tətbiqi (iOS, Android, veb). Bakı.

- Tətbiq: https://app.anacan.az · API: https://api.anacan.az
- Memarlıq: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Buraxılış tarixçəsi: [docs/CHANGELOG.md](docs/CHANGELOG.md)
- İş qaydaları (agentlər və komanda): [AGENTS.md](AGENTS.md), [docs/APPLICATION_BASELINE.md](docs/APPLICATION_BASELINE.md)

## Tez başlanğıc

Node 22 lazımdır.

```sh
npm ci
npm run dev          # Google rejimi, https://api.anacan.az
npm test             # vitest
npm run typecheck    # tsc
npm run lint:ci      # yeni lint xətası yoxdur (scripts/ci/lint-ratchet.mjs)
npm run build
```

Yerli `.env.google` faylı: `node scripts/setup/setup-env-google.mjs`.

## Yoxlamalar (CI)

- GitHub Actions (`.github/workflows/ci.yml`): typecheck, lint ratchet və unit testlər hər push və PR-da. Uğursuzluq merge-i bloklayır (branch protection aktiv olduqda).
- Codemagic (`codemagic.yaml`): mağaza build-i typecheck və unit testlər keçmədən başlamır.

## Əsas sənədlər

| Mövzu | Sənəd |
|---|---|
| Native build və mağaza | [docs/CODEMAGIC.md](docs/CODEMAGIC.md), [docs/mobile/](docs/mobile/) |
| Feature flag və A/B testlər | [docs/EXPERIMENTS.md](docs/EXPERIMENTS.md) |
| Razılıq (consent) | [docs/CONSENT_GATE.md](docs/CONSENT_GATE.md) |
| Google Cloud əməliyyatları | [docs/GOOGLE_CLOUD_MIGRATION.md](docs/GOOGLE_CLOUD_MIGRATION.md) |
| Edge function deploy | [supabase/EDGE_FUNCTIONS_DEPLOY.md](supabase/EDGE_FUNCTIONS_DEPLOY.md) |

Deploy və istehsal (production) dəyişiklikləri yalnız komandanın təsdiqi ilə edilir.
