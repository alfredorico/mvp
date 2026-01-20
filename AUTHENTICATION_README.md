# Authentication System Documentation

## Overview

This API implements a secure JWT-based authentication system with refresh token rotation. The system uses:

- **Access Tokens (JWT)**: Short-lived tokens for API authentication (default: 15 minutes)
- **Refresh Tokens**: Long-lived tokens stored in HTTP-only cookies for obtaining new access tokens (default: 7 days)
- **Token Rotation**: Refresh tokens are automatically rotated on each use to enhance security
- **BCrypt Password Hashing**: Passwords are securely hashed using `has_secure_password`
- **Device Tracking**: Each refresh token tracks device information, IP address, and user agent

## Architecture

### Components

1. **JwtService** (`app/services/jwt_service.rb`): Handles JWT encoding/decoding with HS256 algorithm
2. **AuthenticationService** (`app/services/authentication_service.rb`): Core authentication logic
3. **Authentication Concern** (`app/controllers/concerns/authentication.rb`): Controller middleware for protected routes
4. **User Model** (`app/models/user.rb`): User account with email/password validation
5. **RefreshToken Model** (`app/models/refresh_token.rb`): Manages refresh tokens with device tracking

### Security Features

- JWT tokens signed with secret key from Rails credentials
- Refresh tokens stored as SHA256 hashes in database
- HTTP-only cookies prevent JavaScript access to refresh tokens
- SameSite=Lax cookie protection against CSRF
- Secure flag enabled in production
- Token expiration and revocation support
- Device and IP tracking for audit trails

## API Endpoints

Base URL: `http://localhost:3000/api/v1/auth`

### 1. User Signup

**Endpoint**: `POST /api/v1/auth/signup`

**Request Body**:
```json
{
  "user": {
    "email": "user@example.com",
    "password": "securepassword123",
    "password_confirmation": "securepassword123",
    "name": "John Doe"
  }
}
```

**Response** (201 Created):
```json
{
  "user": {
    "id": 1,
    "email": "user@example.com",
    "name": "John Doe",
    "created_at": "2026-01-11T10:00:00.000Z"
  },
  "access_token": "eyJhbGciOiJIUzI1NiJ9...",
  "expires_in": 900
}
```

**Validations**:
- Email must be valid format and unique
- Password minimum 8 characters
- Password and confirmation must match
- Name is required

**Side Effects**:
- Sets `refresh_token` in HTTP-only cookie
- Cookie expires in 7 days (configurable via `REFRESH_TOKEN_EXPIRY_DAYS`)

---

### 2. User Login

**Endpoint**: `POST /api/v1/auth/login`

**Request Body**:
```json
{
  "user": {
    "email": "user@example.com",
    "password": "securepassword123"
  }
}
```

**Response** (200 OK):
```json
{
  "user": {
    "id": 1,
    "email": "user@example.com",
    "name": "John Doe",
    "created_at": "2026-01-11T10:00:00.000Z"
  },
  "access_token": "eyJhbGciOiJIUzI1NiJ9...",
  "expires_in": 900
}
```

**Error Response** (401 Unauthorized):
```json
{
  "error": "Invalid email or password"
}
```

---

### 3. Refresh Access Token

**Endpoint**: `POST /api/v1/auth/refresh`

**Request**: No body required (uses refresh token from cookie)

**Response** (200 OK):
```json
{
  "access_token": "eyJhbGciOiJIUzI1NiJ9...",
  "expires_in": 900
}
```

**Token Rotation**:
- Old refresh token is revoked
- New refresh token is issued and set in cookie
- This prevents refresh token reuse attacks

**Error Response** (401 Unauthorized):
```json
{
  "error": "Invalid refresh token"
}
```

---

### 4. Logout

**Endpoint**: `DELETE /api/v1/auth/logout`

**Request**: No body required

**Response** (200 OK):
```json
{
  "message": "Logged out successfully"
}
```

**Side Effects**:
- Revokes the current access token immediately (adds JTI to revocation list)
- Revokes the refresh token in database
- Clears the refresh token cookie

### Access Token Revocation (Immediate Logout)

Access tokens are immediately revoked upon logout, providing enhanced security.

**How it works:**
1. When a user logs out, the current access token's JTI (JWT ID) is added to a revocation list in the database
2. All subsequent requests with that token are rejected, even if the token hasn't expired yet
3. This prevents stolen or captured tokens from being used after logout

**Security benefits:**
- **Immediate revocation**: Tokens are invalid instantly after logout (no 15-minute window)
- **Stolen token protection**: Captured tokens can be revoked immediately
- **Audit trail**: Track when and why tokens were revoked

**Database tracking:**
- Revoked tokens are stored in the `revoked_tokens` table
- Each entry includes the JTI, expiration time, and revocation reason
- Expired entries can be cleaned up manually or via scheduled job

**Error response when using revoked token:**
```json
{
  "error": "Token has been revoked"
}
```

---

### 5. Get Current User (Protected Route Example)

**Endpoint**: `GET /api/v1/me`

**Headers**:
```
Authorization: Bearer <access_token>
```

**Response** (200 OK):
```json
{
  "id": 1,
  "email": "user@example.com",
  "name": "John Doe",
  "created_at": "2026-01-11T10:00:00.000Z",
  "updated_at": "2026-01-11T10:00:00.000Z"
}
```

**Error Response** (401 Unauthorized):
```json
{
  "error": "Missing authorization token"
}
```

Or:
```json
{
  "error": "Token has expired"
}
```

---

## cURL Examples

### Setup Variables

```bash
# Base API URL
API_URL="http://localhost:3000/api/v1"

# Cookie jar for storing refresh tokens
COOKIE_JAR="cookies.txt"
```

### 1. Signup

```bash
curl -v \
  -X POST \
  -H "Content-Type: application/json" \
  -c "$COOKIE_JAR" \
  -d '{
    "user": {
      "email": "alice@example.com",
      "password": "password123",
      "password_confirmation": "password123",
      "name": "Alice Smith"
    }
  }' \
  "$API_URL/auth/signup" | jq
```

**Save the access token**:
```bash
ACCESS_TOKEN=$(curl -s \
  -X POST \
  -H "Content-Type: application/json" \
  -c "$COOKIE_JAR" \
  -d '{
    "user": {
      "email": "alice@example.com",
      "password": "password123",
      "password_confirmation": "password123",
      "name": "Alice Smith"
    }
  }' \
  "$API_URL/auth/signup" | jq -r '.access_token')

echo "Access Token: $ACCESS_TOKEN"
```

---

### 2. Login

```bash
curl -v \
  -X POST \
  -H "Content-Type: application/json" \
  -c "$COOKIE_JAR" \
  -d '{
    "user": {
      "email": "alice@example.com",
      "password": "password123"
    }
  }' \
  "$API_URL/auth/login" | jq
```

**Save the access token**:
```bash
ACCESS_TOKEN=$(curl -s \
  -X POST \
  -H "Content-Type: application/json" \
  -c "$COOKIE_JAR" \
  -d '{
    "user": {
      "email": "alice@example.com",
      "password": "password123"
    }
  }' \
  "$API_URL/auth/login" | jq -r '.access_token')

echo "Access Token: $ACCESS_TOKEN"
```

---

### 3. Get Current User (Using Access Token)

```bash
curl -v \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  "$API_URL/me" | jq
```

**Without saved token variable**:
```bash
curl -v \
  -H "Authorization: Bearer eyJhbGciOiJIUzI1NiJ9..." \
  "$API_URL/me" | jq
```

---

### 4. Refresh Access Token

```bash
curl -v \
  -X POST \
  -H "Content-Type: application/json" \
  -b "$COOKIE_JAR" \
  -c "$COOKIE_JAR" \
  "$API_URL/auth/refresh" | jq
```

**Update access token variable**:
```bash
ACCESS_TOKEN=$(curl -s \
  -X POST \
  -b "$COOKIE_JAR" \
  -c "$COOKIE_JAR" \
  "$API_URL/auth/refresh" | jq -r '.access_token')

echo "New Access Token: $ACCESS_TOKEN"
```

---

### 5. Logout

```bash
curl -v \
  -X DELETE \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -b "$COOKIE_JAR" \
  "$API_URL/auth/logout" | jq
```

**Verify token is revoked:**
```bash
# Try to use the same access token after logout
curl -v \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  "$API_URL/me" | jq

# Expected response (401 Unauthorized):
# {
#   "error": "Token has been revoked"
# }
```

**Clean up cookies**:
```bash
rm -f "$COOKIE_JAR"
```

---

## Complete Workflow Example

```bash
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
curl -s \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -b "$COOKIE_JAR" \
  -X DELETE \
  "$API_URL/auth/logout" | jq

echo -e "\n=== 6. Verify token is revoked ==="
echo "Attempting to access protected endpoint with revoked token..."
curl -s \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  "$API_URL/me" | jq
echo "(Should return: Token has been revoked)"

echo -e "\n=== 7. Cleanup ==="
rm -f "$COOKIE_JAR"
echo "Cookie jar removed"
```

---

## Configuration

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `ACCESS_TOKEN_EXPIRY_MINUTES` | 15 | Access token lifetime in minutes |
| `REFRESH_TOKEN_EXPIRY_DAYS` | 7 | Refresh token lifetime in days |

### Rails Credentials

The JWT secret key is stored in Rails encrypted credentials:

```bash
# Edit credentials
EDITOR=nano rails credentials:edit

# Add:
jwt:
  secret_key: your-secret-key-here
```

**Generate a secure secret**:
```bash
rails secret
```

---

## JWT Token Structure

### Access Token Payload

```json
{
  "sub": 1,                              // User ID
  "email": "user@example.com",           // User email
  "type": "access",                      // Token type
  "exp": 1704970800,                     // Expiration timestamp
  "iat": 1704970000,                     // Issued at timestamp
  "jti": "550e8400-e29b-41d4-a716-..."   // Unique token ID
}
```

**Algorithm**: HS256 (HMAC with SHA-256)

---

## Refresh Token Storage

Refresh tokens are stored in the `refresh_tokens` table with the following fields:

- `token_digest`: SHA256 hash of the raw token
- `user_id`: Associated user
- `expires_at`: Expiration timestamp
- `revoked`: Boolean flag for manual revocation
- `device_name`: Parsed from User-Agent (e.g., "Chrome on macOS")
- `device_type`: mobile, tablet, or computer
- `ip_address`: Client IP address
- `user_agent`: Full User-Agent string
- `last_used_at`: Timestamp of last use

---

## Security Considerations

### Protecting Routes

Include the `Authentication` concern in controllers:

```ruby
class Api::V1::MyController < Api::V1::BaseController
  # Authentication is enabled by default via BaseController

  def my_action
    # Access current user via current_user method
    current_user.id
  end
end
```

### Skipping Authentication

```ruby
skip_before_action :authenticate_user!, only: [:public_action]
```

### Revoking All User Sessions

```ruby
user = User.find(1)
user.revoke_all_sessions!  # Revokes all active refresh tokens
```

### Cookie Configuration

Refresh tokens are stored with these security settings:

- `httponly: true` - Prevents JavaScript access
- `secure: true` - HTTPS only (production)
- `same_site: :lax` - CSRF protection
- `path: "/api/v1/auth"` - Limited scope

---

## Error Handling

### Common Error Responses

| Status | Error Message | Cause |
|--------|--------------|-------|
| 401 | "Missing authorization token" | No Authorization header |
| 401 | "Token has expired" | Access token expired |
| 401 | "Token has been revoked" | Access token was revoked (logout) |
| 401 | "Invalid token: ..." | Malformed or invalid JWT |
| 401 | "User not found" | User ID in token doesn't exist |
| 401 | "Invalid email or password" | Login credentials incorrect |
| 401 | "Refresh token not found" | Missing or invalid refresh token |
| 422 | Validation errors | Signup validation failed |

---

## Testing with Different Tools

### Using HTTPie

```bash
# Signup
http POST :3000/api/v1/auth/signup \
  user:='{"email":"test@example.com","password":"pass123","password_confirmation":"pass123","name":"Test"}' \
  --session=myapp

# Get current user
http :3000/api/v1/me \
  Authorization:"Bearer $ACCESS_TOKEN"

# Refresh (uses session cookies)
http POST :3000/api/v1/auth/refresh \
  --session=myapp

# Logout
http DELETE :3000/api/v1/auth/logout \
  --session=myapp
```

### Using Postman

1. **Signup/Login**: Send POST request, Postman automatically stores cookies
2. **Protected Routes**: Add header `Authorization: Bearer <token>`
3. **Refresh**: POST to `/refresh` - cookies sent automatically
4. **Logout**: DELETE to `/logout`

---

## Troubleshooting

### "Missing JWT secret_key in credentials"

Generate credentials:
```bash
EDITOR=nano rails credentials:edit
# Add jwt.secret_key
```

### Cookies not persisting in curl

Ensure you're using both `-b` (read) and `-c` (write) flags:
```bash
curl -b cookies.txt -c cookies.txt ...
```

### Token expired immediately

Check server time synchronization:
```bash
date
```

Adjust `ACCESS_TOKEN_EXPIRY_MINUTES` if needed.

### CORS issues from frontend

Check `config/initializers/cors.rb`:
```ruby
origins ENV.fetch("CORS_ORIGINS", "http://localhost:5173").split(",")
```

---

## Additional Resources

- JWT: https://jwt.io
- Rails has_secure_password: https://api.rubyonrails.org/classes/ActiveModel/SecurePassword/ClassMethods.html
- OWASP JWT Security: https://cheatsheetseries.owasp.org/cheatsheets/JSON_Web_Token_for_Java_Cheat_Sheet.html
