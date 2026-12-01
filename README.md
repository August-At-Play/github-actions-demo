# JUSTIS GitHub Actions demo

A small Python 3.12 FastAPI service demonstrating:

**PR checks -> merge to main -> image tagged with commit SHA -> Azure Container Registry (ACR) -> Azure Container Apps revision.**

`GET /hello` returns the message and `APP_VERSION` (default `local`).
`GET /health` returns `{"status": "ok"}`.

## Setup

Prerequisites: a GitHub repository with a `main` branch, Azure CLI with the
Container Apps extension, Bash (Azure Cloud Shell works), and an Azure subscription.
The setup user needs permission to create Entra app registrations and service
principals, create resources, and assign Azure roles (for example, subscription
Owner plus the appropriate Entra permissions). Azure resources incur charges.

Docker is **not required on your computer**. GitHub's `ubuntu-latest` runners
build and push the container image. You can run the app and tests locally with
Python alone, and run the Azure setup script in Azure Cloud Shell using Bash.

### Values you choose

These are the seven variables at the top of `infra/setup.sh`:

| Variable | Meaning | What to enter |
| --- | --- | --- |
| `LOCATION` | Azure region where the resources will run | Keep `westus2` if suitable for your subscription |
| `RESOURCE_GROUP` | A named folder-like group for this demo's Azure resources | Keep `rg-justis-demo` |
| `ACR_NAME` | Name of the Azure Container Registry that stores your container images | Choose a globally unique name, such as `justisdemowebinar123`; use 5-50 lowercase letters/digits |
| `ENV_NAME` | Name of the Azure Container Apps hosting environment | Keep `justis-demo-env`; this is not the GitHub `dev` environment |
| `APP_NAME` | Name of the actual container app running the FastAPI service | Keep `justis-demo` |
| `GITHUB_ORG` | GitHub organization or personal account that owns the repository | The owner in `https://github.com/OWNER/REPOSITORY` |
| `GITHUB_REPO` | GitHub repository name, not a URL or local folder path | The repository in that URL, for example `github-actions-demo`; omit `.git` |

Keep GitHub owner and repository names' exact casing. The example ACR name is
not reserved for you; choose another if it is already taken.

### Run setup

1. Fill in `ACR_NAME`, `GITHUB_ORG`, and `GITHUB_REPO` in `infra/setup.sh`.
   Review the other four values using the table above.
2. Sign in, select your subscription, and run the script once from the repository root:

   ```bash
   az login
   az account list --output table
   az account set --subscription "<your-subscription-id>"
   bash infra/setup.sh
   ```

   An Azure subscription is the billing and access boundary for the resources.
   Copy the desired subscription's ID from the account list.

3. In GitHub, open **Settings > Environments**, create **dev**, and add the six
   values printed by the script as **environment variables**, not secrets:

   | Variable | Value |
   | --- | --- |
   | `AZURE_CLIENT_ID` | ID of the workflow's Entra application identity, created by the script |
   | `AZURE_TENANT_ID` | ID of the Microsoft Entra directory that manages access to your subscription, read by the script |
   | `AZURE_SUBSCRIPTION_ID` | ID of your selected Azure subscription, read by the script |
   | `ACR_NAME` | Registry name you chose, without `.azurecr.io` |
   | `CONTAINER_APP_NAME` | App name you chose as `APP_NAME` |
   | `RESOURCE_GROUP` | Resource group name you chose |

   You do not invent these IDs or create a client secret. Copy the script's
   printed values into GitHub using the variable names exactly as shown.

4. Push these files to `main`, or run **Build, publish, deploy** manually from
   **Actions** on `main`. Role assignments can take a few minutes to propagate;
   wait and rerun if the first deployment reports an authorization error.
   The workflow's final step prints the URL and calls `/hello`.

The script initially deploys a public placeholder on port 8000. Only the first
workflow deployment installs this demo's endpoints. The workflow uses OIDC with
subject `repo:<GITHUB_ORG>/<GITHUB_REPO>:environment:dev`, not a client secret.
The service principal has `AcrPush` on the registry and `Contributor` on the
resource group. The container app separately has `AcrPull` through its
system-assigned managed identity. ACR admin credentials are disabled.

The commented `environment: AzureUSGovernment` line in `deploy.yml` shows
the Azure login setting only. This demo otherwise targets Azure public cloud;
Government also requires cloud-specific setup, registry DNS, and OIDC audience.

## Demo script

1. Create a branch, change the `/hello` message in `app/main.py`, and update the
   expected message in `tests/test_main.py`. Open a PR targeting `main`.
2. Show `ci.yml`: `on`, read-only `permissions`, `runs-on`, ordered `steps`,
   and `needs: test`. Watch tests pass, then the Docker build with no push.
3. Merge the PR. Show `deploy.yml`: tests first, the `dev` environment, OIDC,
   ACR login, and an image tagged with the full commit SHA, never `latest`.
4. Open the URL from the last workflow step and visit `/hello`. Show the changed
   message and the deployed commit SHA in `version`.
5. In Azure Portal, open the container app's **Revisions and replicas** page.
   Show the new image tag and the previous revision. Single-revision mode routes
   traffic to the new revision once ready and deactivates the old one.
   For rollback, select the previous known-good FastAPI revision and use
   **Copy** to deploy its image and environment settings as a new revision.
   Run a baseline deployment before the webinar so the previous revision is
   FastAPI, not the initial placeholder.

To require successful PR checks before merging, configure a `main` branch
ruleset requiring the PR workflow's `test` and `build` checks.

## Run locally

Install Python 3.12, then in PowerShell:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
python -m pytest
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

In Bash, activate with `source .venv/bin/activate` instead.
Visit `http://localhost:8000/hello` or `http://localhost:8000/health`.
Set `APP_VERSION` in your shell to override `local`.

Optional, only if Docker is installed and running locally:

```bash
docker build -t justis-demo:local .
docker run --rm -p 8000:8000 -e APP_VERSION=local justis-demo:local
```
