#!/bin/bash
# Creates stand-ins for the two private Firebase files, so that a test build compiles and starts.
# They have the format that Firebase checks for, but belong to no project.
set -e

API_KEY="AIza$(printf '0%.0s' {1..35})"
APP_ID="1:100000000000:android:0000000000000000000000"
SENDER_ID="100000000000"
PROJECT_ID="placeholder-test-build"

cat > lib/firebase_options.dart <<DART
import "package:firebase_core/firebase_core.dart";

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
        apiKey: "$API_KEY",
        appId: "$APP_ID",
        messagingSenderId: "$SENDER_ID",
        projectId: "$PROJECT_ID",
        storageBucket: "$PROJECT_ID.appspot.com",
      );
}
DART

cat > android/app/google-services.json <<JSON
{
  "project_info": {
    "project_number": "$SENDER_ID",
    "project_id": "$PROJECT_ID",
    "storage_bucket": "$PROJECT_ID.appspot.com"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "$APP_ID",
        "android_client_info": { "package_name": "com.kelownamasjid.android.app" }
      },
      "oauth_client": [],
      "api_key": [{ "current_key": "$API_KEY" }],
      "services": { "appinvite_service": { "other_platform_oauth_client": [] } }
    }
  ],
  "configuration_version": "1"
}
JSON
