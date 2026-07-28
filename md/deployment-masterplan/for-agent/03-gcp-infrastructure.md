# 03 — GCP Infrastructure (staging first, prod is a re-run)

Scripted `gcloud` (checked into `infra/gcp/` as numbered shell scripts) rather
than Terraform — two near-static environments don't justify TF state
management for this team; revisit if infra churn grows. Every command below is
idempotent or safely re-runnable. Substitute `$PROJECT`
(`renier-express-staging` | `renier-express-prod`), `$REGION=asia-southeast1`.

## §1 Projects & APIs

```bash
gcloud projects create $PROJECT --name="Renier Express (staging|prod)"
gcloud billing projects link $PROJECT --billing-account=$BILLING_ACCT
gcloud services enable --project=$PROJECT \
  run.googleapis.com sqladmin.googleapis.com storage.googleapis.com \
  secretmanager.googleapis.com artifactregistry.googleapis.com \
  cloudbuild.googleapis.com identitytoolkit.googleapis.com \
  cloudscheduler.googleapis.com monitoring.googleapis.com logging.googleapis.com \
  iamcredentials.googleapis.com
```

Firebase: add both GCP projects at console.firebase.google.com (Auth:
enable Email/Password provider; register Android apps — doc 06 §2 for
applicationIds; download `google-services.json` per env). Grab the **Web API
key** (project settings) → becomes `FIREBASE_WEB_API_KEY` secret.

Budgets (owner asked for alarms): `gcloud billing budgets create` — $10/$20/$40
thresholds on each project (or via console once).

## §2 Service accounts & IAM (least privilege)

```bash
gcloud iam service-accounts create run-api    --project=$PROJECT --display-name="Cloud Run runtime"
gcloud iam service-accounts create gh-deploy  --project=$PROJECT --display-name="GitHub Actions deployer"

P=$PROJECT; RUN_SA=run-api@$P.iam.gserviceaccount.com; CI_SA=gh-deploy@$P.iam.gserviceaccount.com
gcloud projects add-iam-policy-binding $P --member=serviceAccount:$RUN_SA --role=roles/cloudsql.client
gcloud projects add-iam-policy-binding $P --member=serviceAccount:$RUN_SA --role=roles/secretmanager.secretAccessor
gcloud projects add-iam-policy-binding $P --member=serviceAccount:$RUN_SA --role=roles/firebaseauth.admin
# bucket-scoped, not project-wide:
gcloud storage buckets add-iam-policy-binding gs://renier-uploads-$ENV --member=serviceAccount:$RUN_SA --role=roles/storage.objectAdmin
gcloud storage buckets add-iam-policy-binding gs://renier-ml-$ENV      --member=serviceAccount:$RUN_SA --role=roles/storage.objectAdmin
# V4 signing without a key file:
gcloud iam service-accounts add-iam-policy-binding $RUN_SA --member=serviceAccount:$RUN_SA --role=roles/iam.serviceAccountTokenCreator
# CI: deploy + push images + run as the runtime SA
gcloud projects add-iam-policy-binding $P --member=serviceAccount:$CI_SA --role=roles/run.developer
gcloud projects add-iam-policy-binding $P --member=serviceAccount:$CI_SA --role=roles/artifactregistry.writer
gcloud iam service-accounts add-iam-policy-binding $RUN_SA --member=serviceAccount:$CI_SA --role=roles/iam.serviceAccountUser
```

Workload Identity Federation for GitHub (no downloaded keys):

```bash
gcloud iam workload-identity-pools create github --project=$P --location=global
gcloud iam workload-identity-pools providers create-oidc github-oidc \
  --project=$P --location=global --workload-identity-pool=github \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
  --attribute-condition="assertion.repository=='<OWNER>/<REPO>'"
gcloud iam service-accounts add-iam-policy-binding $CI_SA \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/<PROJ_NUM>/locations/global/workloadIdentityPools/github/attribute.repository/<OWNER>/<REPO>"
```

## §3 Cloud SQL

```bash
gcloud sql instances create renier-sql --project=$P \
  --database-version=POSTGRES_15 --region=$REGION \
  --tier=db-f1-micro            # prod: db-g1-small
  --storage-size=10GB --storage-auto-increase \
  --backup-start-time=18:00     # 02:00 PH
  --enable-point-in-time-recovery \
  --maintenance-window-day=SUN --maintenance-window-hour=19
gcloud sql databases create renier --instance=renier-sql
gcloud sql users create renier_api --instance=renier-sql --password=<generated>
```

Notes: shared-core tiers carry no SLA — acceptable for this scale, documented
tradeoff; upgrade path is `gcloud sql instances patch --tier=…` (minutes of
downtime). No public authorized networks; local admin access via
`cloud-sql-proxy`. **Staging cost control:** `gcloud sql instances patch
renier-sql --activation-policy=NEVER` when idle, `ALWAYS` to resume.

`DATABASE_URL` (unix socket form used by `pg`):
`postgres://renier_api:<pw>@localhost/renier?host=/cloudsql/$P:$REGION:renier-sql`

## §4 Buckets

```bash
gcloud storage buckets create gs://renier-uploads-$ENV --project=$P \
  --location=$REGION --uniform-bucket-level-access --public-access-prevention
gcloud storage buckets create gs://renier-ml-$ENV --project=$P \
  --location=$REGION --uniform-bucket-level-access --public-access-prevention
```

## §5 Secrets

```bash
printf '%s' "$DATABASE_URL" | gcloud secrets create DATABASE_URL --data-file=- --project=$P
printf '%s' "$FIREBASE_WEB_API_KEY" | gcloud secrets create FIREBASE_WEB_API_KEY --data-file=- --project=$P
```
(Anything else that is secret-shaped — Maps server keys if ever added — same
pattern. Non-secrets stay as plain env vars in the deploy command.)

## §6 Cloud Run service (first deploy; CI owns subsequent ones)

```bash
gcloud run deploy renier-api --project=$P --region=$REGION \
  --image=$REGION-docker.pkg.dev/$P/renier/api:$TAG \
  --service-account=$RUN_SA \
  --add-cloudsql-instances=$P:$REGION:renier-sql \
  --set-secrets=DATABASE_URL=DATABASE_URL:latest,FIREBASE_WEB_API_KEY=FIREBASE_WEB_API_KEY:latest \
  --set-env-vars=NODE_ENV=production,PERSISTENCE_MODE=postgres,GCS_UPLOADS_BUCKET=renier-uploads-$ENV,GCS_ML_BUCKET=renier-ml-$ENV,FIREBASE_PROJECT_ID=$P \
  --memory=2Gi --cpu=1 --concurrency=40 --timeout=3600 \
  --min-instances=0 --max-instances=3 --session-affinity \
  --allow-unauthenticated \
  --startup-probe=httpGet.path=/healthz,initialDelaySeconds=5,periodSeconds=5,failureThreshold=6
```

`--allow-unauthenticated` is correct: app-level auth is the NestJS guard.
Migrations run as a separate step before deploy (doc 04 §3), via
`cloud-sql-proxy` in CI — not at container boot.

## §7 Scheduled sweeps (optional determinism upgrade)

In-process timers (intraday expiry / GPS retention) only tick while an
instance is warm. If exactness matters, expose
`POST /internal/sweeps` (guard: OIDC-authenticated Cloud Scheduler service
account, verified via `Authorization: Bearer` audience check) and:

```bash
gcloud scheduler jobs create http intraday-sweep --project=$P --location=$REGION \
  --schedule="* * * * *" --uri=https://<run-url>/internal/sweeps \
  --oidc-service-account-email=$RUN_SA --http-method=POST
```

This also conveniently keeps an instance warm during business hours. Defer if
G1 testing shows the lazy guards are sufficient (they are functionally
correct; the sweep only affects notification timeliness).

## §8 Monitoring baseline

- Uptime check on `GET /healthz` (1 min, 3 regions) → alert to owner email.
- Log-based alert: severity>=ERROR count > 5/5min on `renier-api`.
- Dashboards: Cloud Run request count/latency/instance count; Cloud SQL CPU,
  storage, connections (watch: `pg` pool max 5 × instances ≤ db-g1-small's
  ~25-conn practical budget — raise tier before raising max-instances).
- Maps API: set quota caps on the Android Maps SDK key in the console
  (protects against key abuse; key is restricted to the app's SHA-1 +
  applicationId — doc 06 §2).
