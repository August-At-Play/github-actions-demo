#!/usr/bin/env bash
set -euo pipefail

# Edit these values before running once in Bash with Azure CLI signed in.
LOCATION="westus2"
RESOURCE_GROUP="rg-justis-demo"
ACR_NAME="YOUR_UNIQUE_ACR_NAME" # Globally unique, 5-50 lowercase letters/digits.
ENV_NAME="justis-demo-env"
APP_NAME="justis-demo"
GITHUB_ORG="August-At-Play" # Organization or personal account, exact GitHub casing.
GITHUB_REPO="github-actions-demo"

if [[ "$ACR_NAME" == YOUR_* || "$GITHUB_ORG" == YOUR_* || "$GITHUB_REPO" == YOUR_* ]]; then
  echo "Fill in ACR_NAME, GITHUB_ORG and GITHUB_REPO at the top of this script." >&2
  exit 1
fi

SUBSCRIPTION_ID=$(az account show --query id --output tsv)
TENANT_ID=$(az account show --query tenantId --output tsv)

az extension add --name containerapp --upgrade
az provider register --namespace Microsoft.App --wait
az provider register --namespace Microsoft.ContainerRegistry --wait

# 1. Create the hosting resources. RBAC mode supports AcrPush and AcrPull.
az group create --name "$RESOURCE_GROUP" --location "$LOCATION" --output none
ACR_ID=$(az acr create --name "$ACR_NAME" --resource-group "$RESOURCE_GROUP" \
  --sku Basic --admin-enabled false --role-assignment-mode rbac --query id --output tsv)
az containerapp env create --name "$ENV_NAME" --resource-group "$RESOURCE_GROUP" \
  --location "$LOCATION" --logs-destination none --output none

# This public placeholder listens on 8000 without overriding the container command.
# The first workflow deployment replaces it with our FastAPI image.
az containerapp create --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" \
  --environment "$ENV_NAME" --image traefik/whoami:v1.11.0 \
  --ingress external --target-port 8000 --env-vars WHOAMI_PORT_NUMBER=8000 \
  --system-assigned --revisions-mode single --output none

# 2. Create an Entra app and service principal, without a password.
CLIENT_ID=$(az ad app create --display-name "$GITHUB_REPO-actions" --query appId --output tsv)
SP_ID=$(az ad sp create --id "$CLIENT_ID" --query id --output tsv)

# 3. Trust only jobs that use the GitHub environment named dev.
az ad app federated-credential create --id "$CLIENT_ID" --parameters "{
  \"name\": \"github-dev\",
  \"issuer\": \"https://token.actions.githubusercontent.com\",
  \"subject\": \"repo:$GITHUB_ORG/$GITHUB_REPO:environment:dev\",
  \"audiences\": [\"api://AzureADTokenExchange\"]
}" --output none

# 4. Let the workflow push images and update resources in this resource group.
RG_ID=$(az group show --name "$RESOURCE_GROUP" --query id --output tsv)
az role assignment create --assignee-object-id "$SP_ID" --assignee-principal-type ServicePrincipal \
  --role AcrPush --scope "$ACR_ID" --output none
az role assignment create --assignee-object-id "$SP_ID" --assignee-principal-type ServicePrincipal \
  --role Contributor --scope "$RG_ID" --output none

# 5. The running app pulls images using its own managed identity.
APP_PRINCIPAL_ID=$(az containerapp show --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" \
  --query identity.principalId --output tsv)
az role assignment create --assignee-object-id "$APP_PRINCIPAL_ID" --assignee-principal-type ServicePrincipal \
  --role AcrPull --scope "$ACR_ID" --output none
az containerapp registry set --name "$APP_NAME" --resource-group "$RESOURCE_GROUP" \
  --server "$ACR_NAME.azurecr.io" --identity system --output none

# 6. These are configuration variables, not secrets.
printf '\nAdd these GitHub environment variables to dev:\n'
printf 'AZURE_CLIENT_ID=%s\n' "$CLIENT_ID"
printf 'AZURE_TENANT_ID=%s\n' "$TENANT_ID"
printf 'AZURE_SUBSCRIPTION_ID=%s\n' "$SUBSCRIPTION_ID"
printf 'ACR_NAME=%s\n' "$ACR_NAME"
printf 'CONTAINER_APP_NAME=%s\n' "$APP_NAME"
printf 'RESOURCE_GROUP=%s\n' "$RESOURCE_GROUP"
