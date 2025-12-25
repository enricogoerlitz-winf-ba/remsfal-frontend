#!/bin/bash

###############################################################################
# REMSFAL Frontend - Azure Container Registry Deployment Script
###############################################################################
#
# This script builds the Vue.js frontend, runs tests, creates a Docker image,
# and pushes it to Azure Container Registry (ACR).
#
# USAGE:
#   chmod +x .github/workflows/deploy-to-acr.sh
#   ./.github/workflows/deploy-to-acr.sh <ACR_NAME> <ACR_USERNAME> <ACR_PASSWORD> [IMAGE_TAG]
#
# EXAMPLE DEPLOYMENT:
#   ./.github/workflows/deploy-to-acr.sh rmsfldevweuacr rmsfldevweuacr "YOUR_PASSWORD_HERE" v1.0.0
#   ./.github/workflows/deploy-to-acr.sh rmsfldevweuacr rmsfldevweuacr "YOUR_PASSWORD_HERE" latest
#
# EXAMPLE: PULL AND RUN LOCALLY
#   # 1. Login to ACR
#   docker login rmsfldevweuacr.azurecr.io -u rmsfldevweuacr -p "YOUR_PASSWORD_HERE"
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
#   ACR_USERNAME  - ACR username (typically same as ACR_NAME)
#   ACR_PASSWORD  - ACR password or access token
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
if [ $# -lt 3 ]; then
    log_error "Missing required parameters"
    echo ""
    echo "Usage: $0 <ACR_NAME> <ACR_USERNAME> <ACR_PASSWORD> [IMAGE_TAG] [CONTAINER_APP_NAME] [RESOURCE_GROUP]"
    echo ""
    echo "Example:"
    echo "  $0 rmsfldevweuacr rmsfldevweuacr \"YOUR_PASSWORD_HERE\" latest"
    echo "  $0 rmsfldevweuacr rmsfldevweuacr \"YOUR_PASSWORD_HERE\" latest rmsfl-dev-weu-ca-frontend rmsfl-dev-weu-rg"
    echo ""
    exit 1
fi

ACR_NAME="$1"
ACR_USERNAME="$2"
ACR_PASSWORD="$3"
IMAGE_TAG="${4:-latest}"
CONTAINER_APP_NAME="${5:-}"
RESOURCE_GROUP="${6:-}"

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

if ! command -v docker &> /dev/null; then
    log_error "Docker is not installed. Please install Docker first."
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

# Step 6: Login to ACR
log_info "Step 6/7: Logging in to Azure Container Registry..."

echo "${ACR_PASSWORD}" | docker login "${ACR_LOGIN_SERVER}" \
    --username "${ACR_USERNAME}" \
    --password-stdin

if [ $? -ne 0 ]; then
    log_error "Failed to login to ACR"
    exit 1
fi

log_success "Successfully logged in to ACR"
echo ""

log_info "Step 7/7: Building and pushing Docker image to ACR..."
log_warning "Building for linux/amd64 platform (required for Azure Container Apps)"

docker buildx build \
    --platform linux/amd64 \
    --push \
    -f "${DOCKERFILE_PATH}" \
    -t "${FULL_IMAGE_NAME}" \
    .

if [ $? -ne 0 ]; then
    log_error "Failed to build and push Docker image to ACR"
    exit 1
fi

log_success "Docker image built and pushed successfully!"
echo ""

# Step 8: Update Container App (optional)
if [ -n "${CONTAINER_APP_NAME}" ] && [ -n "${RESOURCE_GROUP}" ]; then
    log_info "Step 8/8: Updating Azure Container App..."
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
