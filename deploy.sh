#!/bin/bash

# Exit on error
set -e

# Configuration
SERVICE_NAME="monopoly-central-bank"
REGION="asia-southeast2"

# Get project ID
PROJECT_ID=$(gcloud config get-value project)

echo "🚀 Starting deployment for project: $PROJECT_ID"
echo "📦 Building container image using Cloud Build..."

# Submit to Cloud Build
gcloud builds submit --tag gcr.io/$PROJECT_ID/$SERVICE_NAME

echo "🚀 Deploying to Cloud Run..."

# Deploy to Cloud Run
gcloud run deploy $SERVICE_NAME \
  --image gcr.io/$PROJECT_ID/$SERVICE_NAME \
  --platform managed \
  --region $REGION \
  --allow-unauthenticated

echo "✅ Deployment complete!"
gcloud run services describe $SERVICE_NAME --platform managed --region $REGION --format 'value(status.url)'
