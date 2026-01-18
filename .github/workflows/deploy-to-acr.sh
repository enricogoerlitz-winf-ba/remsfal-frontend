#!/bin/bash

###############################################################################
# REMSFAL Frontend - Azure Container Registry Deployment Script
###############################################################################
#
# This script builds the Vue.js frontend, runs tests, creates a Docker image,
# and pushes it to Azure Container Registry (ACR) using ACR Build Tasks.
#
# NOTE: Uses 'az acr build' to build on Azure's amd64 infrastructure,
#       avoiding emulation issues on Apple Silicon Macs.
#
# USAGE:
#   chmod +x .github/workflows/deploy-to-acr.sh
#   ./.github/workflows/deploy-to-acr.sh <ACR_NAME> [IMAGE_TAG]
#
# PREREQUISITES:
#   - Azure CLI installed and logged in (az login)
#   - Node.js and npm installed
#
# EXAMPLE DEPLOYMENT:
#   ./.github/workflows/deploy-to-acr.sh rmsfldevweuacr v1.0.0
#   ./.github/workflows/deploy-to-acr.sh rmsfldevweuacr latest
#
# EXAMPLE: PULL AND RUN LOCALLY
#   # 1. Login to ACR
#   az acr login --name rmsfldevweuacr
#
#   # 2. Pull the image
#   docker pull rmsfldevweuacr.azurecr.io/remsfal-frontend:latest
#
#   # 3. Run the container
#   docker run -d -p 8001:80 --name remsfal-frontend rmsfldevweuacr.azurecr.io/remsfal-frontend:latest
#
#   # 4. Access the app at http://localhost:8001
#
# PARAMETERS:
#   ACR_NAME      - Name of the Azure Container Registry (e.g., rmsfldevweuacr)
#   IMAGE_TAG     - (Optional) Docker image tag (default: latest)
#
###############################################################################

set -e  # Exit on error
set -u  # Exit on undefined variable

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Validate input parameters
if [ $# -lt 1 ]; then
    log_error "Missing required parameters"
    echo ""
    echo "Usage: $0 <ACR_NAME> [IMAGE_TAG] [CONTAINER_APP_NAME] [RESOURCE_GROUP]"
    echo ""
    echo "Prerequisites:"
    echo "  - Azure CLI installed and logged in (az login)"
    echo "  - Node.js and npm installed"
    echo ""
    echo "Example:"
    echo "  $0 rmsfldevweuacr latest"
    echo "  $0 rmsfldevweuacr latest rmsfl-dev-weu-ca-frontend rmsfl-dev-weu-rg"
    echo ""
    exit 1
fi

ACR_NAME="$1"
IMAGE_TAG="${2:-latest}"
CONTAINER_APP_NAME="${3:-}"
RESOURCE_GROUP="${4:-}"

# Configuration
ACR_LOGIN_SERVER="${ACR_NAME}.azurecr.io"
IMAGE_NAME="remsfal-frontend"
FULL_IMAGE_NAME="${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${IMAGE_TAG}"
DOCKERFILE_PATH="./docker/Dockerfile"

log_info "Starting REMSFAL Frontend deployment to ACR..."
log_info "ACR: ${ACR_LOGIN_SERVER}"
log_info "Image: ${FULL_IMAGE_NAME}"
echo ""

# Step 1: Check prerequisites
log_info "Step 1/7: Checking prerequisites..."

if ! command -v node &> /dev/null; then
    log_error "Node.js is not installed. Please install Node.js first."
    exit 1
fi

if ! command -v npm &> /dev/null; then
    log_error "npm is not installed. Please install npm first."
    exit 1
fi

if ! command -v az &> /dev/null; then
    log_error "Azure CLI is not installed. Please install it first:"
    log_info "  brew install azure-cli  (macOS)"
    log_info "  curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash  (Linux)"
    exit 1
fi

log_success "All prerequisites are met"
echo ""

# Step 2: Install dependencies
log_info "Step 2/7: Installing dependencies..."
npm ci
log_success "Dependencies installed"
echo ""

# Step 3: Run linting
log_info "Step 3/7: Running linting checks..."

log_info "Running ESLint..."
npm run lint

log_info "Running Stylelint..."
npm run stylelint

log_success "Linting checks passed"
echo ""

# Step 4: Run unit tests
log_info "Step 4/7: Running unit tests with Vitest..."
npm run test:unit
log_success "Unit tests passed"
echo ""

# Step 5: Build the application
log_info "Step 5/7: Building the application..."
npm run build

if [ ! -d "dist" ]; then
    log_error "Build failed - dist directory not found"
    exit 1
fi

log_success "Application built successfully"
echo ""

# Step 6: Build and Push Docker image using ACR Build Tasks
log_info "Step 6/7: Building Docker image on Azure (ACR Build Tasks)..."
log_info "Building on Azure's amd64 infrastructure (avoids local emulation issues)"
log_info "Target image: ${FULL_IMAGE_NAME}"
echo ""

az acr build \
    --registry "${ACR_NAME}" \
    --image "${IMAGE_NAME}:${IMAGE_TAG}" \
    --file "${DOCKERFILE_PATH}" \
    --platform linux/amd64 \
    . \
    || { log_error "ACR Build failed"; exit 1; }

log_success "Docker image built and pushed successfully!"
echo ""

# Step 7: Update Container App (optional)
if [ -n "${CONTAINER_APP_NAME}" ] && [ -n "${RESOURCE_GROUP}" ]; then
    log_info "Step 7/7: Updating Azure Container App..."
    log_info "Container App: ${CONTAINER_APP_NAME}"
    log_info "Resource Group: ${RESOURCE_GROUP}"
    
    az containerapp update \
        --name "${CONTAINER_APP_NAME}" \
        --resource-group "${RESOURCE_GROUP}" \
        --image "${FULL_IMAGE_NAME}" \
        --output none
    
    if [ $? -ne 0 ]; then
        log_error "Failed to update Container App"
        exit 1
    fi
    
    log_success "Container App updated successfully!"
    echo ""
fi

# Summary
echo "======================================================================"
log_success "DEPLOYMENT COMPLETED SUCCESSFULLY!"
echo "======================================================================"
echo ""
echo "Image Details:"
echo "  Registry: ${ACR_LOGIN_SERVER}"
echo "  Image:    ${IMAGE_NAME}"
echo "  Tag:      ${IMAGE_TAG}"
echo "  Full:     ${FULL_IMAGE_NAME}"
echo ""
if [ -n "${CONTAINER_APP_NAME}" ] && [ -n "${RESOURCE_GROUP}" ]; then
    echo "Container App: ${CONTAINER_APP_NAME}"
    echo "Resource Group: ${RESOURCE_GROUP}"
    echo "A new revision has been created and deployed."
else
    echo "You can now deploy this image to your Azure services."
fi
echo "======================================================================"
