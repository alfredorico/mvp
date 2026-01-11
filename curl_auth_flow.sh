#!/bin/bash

# Configuration
API_URL="http://localhost:3000/api/v1"
COOKIE_JAR="cookies.txt"

echo "=== 1. Creating new user ==="
RESPONSE=$(curl -s -c "$COOKIE_JAR" \
  -X POST \
  -H "Content-Type: application/json" \
  -d '{
    "user": {
      "email": "test@example.com",
      "password": "testpass123",
      "password_confirmation": "testpass123",
      "name": "Test User"
    }
  }' \
  "$API_URL/auth/signup")

echo "$RESPONSE" | jq
ACCESS_TOKEN=$(echo "$RESPONSE" | jq -r '.access_token')
echo "Access token stored: ${ACCESS_TOKEN:0:20}..."

echo -e "\n=== 2. Accessing protected endpoint ==="
curl -s \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  "$API_URL/me" | jq

echo -e "\n=== 3. Refreshing access token ==="
RESPONSE=$(curl -s -b "$COOKIE_JAR" -c "$COOKIE_JAR" \
  -X POST \
  "$API_URL/auth/refresh")

echo "$RESPONSE" | jq
ACCESS_TOKEN=$(echo "$RESPONSE" | jq -r '.access_token')
echo "New access token: ${ACCESS_TOKEN:0:20}..."

echo -e "\n=== 4. Using new access token ==="
curl -s \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  "$API_URL/me" | jq

echo -e "\n=== 5. Logging out ==="
curl -s -b "$COOKIE_JAR" \
  -X DELETE \
  "$API_URL/auth/logout" | jq

echo -e "\n=== 6. Cleanup ==="
rm -f "$COOKIE_JAR"
echo "Cookie jar removed"
