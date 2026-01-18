# MFA Implementation Plan for Rails JWT API

## Current Authentication Overview

The app uses a **JWT Access Token + Refresh Token** pattern with:
- [User model](../app/models/user.rb) with bcrypt password hashing
- [RefreshToken model](../app/models/refresh_token.rb) for session management
- [JwtService](../app/services/jwt_service.rb) for token encoding/decoding
- [AuthenticationService](../app/services/authentication_service.rb) orchestrating auth flows
- [AuthController](../app/controllers/api/v1/auth_controller.rb) with signup/login/refresh/logout endpoints

---

## Is MFA Doable?

**Yes, absolutely!** The current architecture is well-suited for MFA because:

1. **Clean service layer** - `AuthenticationService` can be extended for MFA flows
2. **JWT with claims** - Can add MFA-related claims (e.g., `mfa_verified: true`)
3. **Database-backed sessions** - `RefreshToken` model can track MFA status
4. **Modular design** - New models/services can be added without disrupting existing code

---

## Recommended MFA Approach: TOTP (Time-based One-Time Password)

TOTP is the industry standard (Google Authenticator, Authy, 1Password, etc.) and works well for APIs.

---

## Google Authenticator & Compatible Apps

### How It Works

This implementation uses **TOTP (Time-based One-Time Password)** which is the exact standard that Google Authenticator implements:

1. **Your API generates a TOTP secret** using the `rotp` gem
2. **The secret is encoded into a QR code** (or shown as a manual entry code)
3. **User scans the QR code with Google Authenticator**
4. **Google Authenticator generates 6-digit codes** every 30 seconds
5. **Your API verifies those codes** using the same TOTP algorithm

### The Provisioning URI

The `provisioning_uri` follows the standard format that Google Authenticator expects:

```
otpauth://totp/YourApp:user@email.com?secret=BASE32SECRET&issuer=YourApp
```

When the user scans this as a QR code, Google Authenticator automatically:
- Adds the account to its list
- Shows "YourApp" as the issuer
- Displays the user's email
- Generates valid 6-digit codes every 30 seconds

### The Key Code

This is what makes it work with Google Authenticator:

```ruby
# In MfaService
secret = ROTP::Base32.random
totp = ROTP::TOTP.new(secret, issuer: "YourApp")
provisioning_uri = totp.provisioning_uri(user.email)  # Google Authenticator scans this
qr_code_svg = RQRCode::QRCode.new(provisioning_uri).as_svg(...)
```

The `rotp` gem implements **RFC 6238 (TOTP)** which is exactly what Google Authenticator uses.

### Compatible Authenticator Apps

The TOTP standard means this implementation works with **all** authenticator apps:

| App | Compatible |
|-----|------------|
| Google Authenticator | Yes |
| Microsoft Authenticator | Yes |
| Authy | Yes |
| 1Password | Yes |
| Bitwarden | Yes |
| LastPass Authenticator | Yes |
| Any TOTP-compliant app | Yes |

---

## Suggested Implementation Components

### 1. New Model: `MfaCredential`

Stores the user's TOTP secret and backup codes.

```ruby
# app/models/mfa_credential.rb
class MfaCredential < ApplicationRecord
  belongs_to :user

  # Attributes:
  # - otp_secret: string (encrypted) - The TOTP secret key
  # - enabled: boolean - Whether MFA is active
  # - backup_codes: text (encrypted, JSON array) - One-time recovery codes
  # - backup_codes_generated_at: datetime
  # - verified_at: datetime - When MFA was first verified

  encrypts :otp_secret
  encrypts :backup_codes

  validates :otp_secret, presence: true
  validates :user_id, uniqueness: true

  def generate_backup_codes!
    codes = 10.times.map { SecureRandom.hex(4).upcase } # 8-char codes
    update!(
      backup_codes: codes.to_json,
      backup_codes_generated_at: Time.current
    )
    codes # Return plain codes to show user once
  end

  def consume_backup_code!(code)
    codes = JSON.parse(backup_codes)
    return false unless codes.include?(code.upcase)

    codes.delete(code.upcase)
    update!(backup_codes: codes.to_json)
    true
  end

  def verify_totp(code)
    totp = ROTP::TOTP.new(otp_secret, issuer: "YourApp")
    totp.verify(code, drift_behind: 30, drift_ahead: 30)
  end

  def backup_codes_remaining
    return 0 unless backup_codes.present?
    JSON.parse(backup_codes).length
  end
end
```

**Purpose:** Securely stores TOTP secrets and backup codes with Rails 7+ encryption.

---

### 2. New Service: `MfaService`

Handles MFA setup, verification, and provisioning.

```ruby
# app/services/mfa_service.rb
class MfaService
  Result = Struct.new(:success?, :data, :error, keyword_init: true)

  # Generate a new TOTP secret for setup (not yet enabled)
  def self.initiate_setup(user)
    return Result.new(success?: false, error: "MFA already enabled") if user.mfa_enabled?

    secret = ROTP::Base32.random
    totp = ROTP::TOTP.new(secret, issuer: "YourApp")
    provisioning_uri = totp.provisioning_uri(user.email)

    # Store unverified credential
    credential = user.build_mfa_credential(otp_secret: secret, enabled: false)
    credential.save!

    Result.new(
      success?: true,
      data: {
        secret: secret,  # Show to user for manual entry
        provisioning_uri: provisioning_uri,  # For QR code
        qr_code_svg: generate_qr_svg(provisioning_uri)
      }
    )
  end

  # Verify first TOTP code to complete setup
  def self.confirm_setup(user, code)
    credential = user.mfa_credential
    return Result.new(success?: false, error: "No MFA setup in progress") unless credential
    return Result.new(success?: false, error: "MFA already enabled") if credential.enabled?

    unless credential.verify_totp(code)
      return Result.new(success?: false, error: "Invalid code")
    end

    backup_codes = credential.generate_backup_codes!
    credential.update!(enabled: true, verified_at: Time.current)

    Result.new(
      success?: true,
      data: { backup_codes: backup_codes }  # Show once, user must save
    )
  end

  # Verify TOTP during login
  def self.verify(user, code)
    credential = user.mfa_credential
    return Result.new(success?: false, error: "MFA not enabled") unless credential&.enabled?

    # Try TOTP first
    if credential.verify_totp(code)
      return Result.new(success?: true)
    end

    # Try backup code
    if credential.consume_backup_code!(code)
      return Result.new(success?: true, data: { used_backup_code: true })
    end

    Result.new(success?: false, error: "Invalid code")
  end

  # Disable MFA (requires password confirmation)
  def self.disable(user, password)
    unless user.authenticate(password)
      return Result.new(success?: false, error: "Invalid password")
    end

    user.mfa_credential&.destroy
    Result.new(success?: true)
  end

  private

  def self.generate_qr_svg(uri)
    RQRCode::QRCode.new(uri).as_svg(
      color: "000",
      shape_rendering: "crispEdges",
      module_size: 4
    )
  end
end
```

**Purpose:** Encapsulates all MFA logic - setup, verification, backup codes, disable.

---

### 3. Modified: `AuthenticationService`

Add MFA-aware login flow.

```ruby
# Modifications to app/services/authentication_service.rb

# New result fields:
Result = Struct.new(:success?, :user, :access_token, :refresh_token,
                    :refresh_token_record, :error, :mfa_required,
                    :mfa_token, keyword_init: true)

def self.login(email:, password:, request:)
  user = User.find_by(email: email)

  unless user&.authenticate(password)
    return Result.new(success?: false, error: "Invalid credentials")
  end

  # Check if MFA is required
  if user.mfa_enabled?
    # Issue a short-lived MFA token instead of access token
    mfa_token = JwtService.encode(
      { sub: user.id, type: "mfa_pending" },
      expiration: 5.minutes.from_now
    )
    return Result.new(
      success?: true,
      mfa_required: true,
      mfa_token: mfa_token,
      user: nil,  # Don't expose user data yet
      access_token: nil
    )
  end

  # No MFA - proceed with normal login
  issue_tokens(user, request)
end

# New method for MFA verification step
def self.verify_mfa(mfa_token:, code:, request:)
  begin
    payload = JwtService.decode(mfa_token)
    raise "Invalid token type" unless payload[:type] == "mfa_pending"

    user = User.find(payload[:sub])
    result = MfaService.verify(user, code)

    unless result.success?
      return Result.new(success?: false, error: result.error)
    end

    # MFA verified - issue real tokens
    issue_tokens(user, request)
  rescue => e
    Result.new(success?: false, error: "Invalid or expired MFA session")
  end
end
```

**Purpose:** Adds a two-step login flow when MFA is enabled.

---

### 4. New Controller: `MfaController`

API endpoints for MFA management.

```ruby
# app/controllers/api/v1/mfa_controller.rb
module Api
  module V1
    class MfaController < BaseController
      skip_before_action :authenticate_user!, only: [:verify]

      # POST /api/v1/mfa/setup - Start MFA enrollment
      def setup
        result = MfaService.initiate_setup(current_user)

        if result.success?
          render json: {
            secret: result.data[:secret],
            provisioning_uri: result.data[:provisioning_uri],
            qr_code_svg: result.data[:qr_code_svg]
          }
        else
          render json: { error: result.error }, status: :unprocessable_entity
        end
      end

      # POST /api/v1/mfa/confirm - Confirm setup with first code
      def confirm
        result = MfaService.confirm_setup(current_user, params[:code])

        if result.success?
          render json: {
            message: "MFA enabled successfully",
            backup_codes: result.data[:backup_codes]  # Show once!
          }
        else
          render json: { error: result.error }, status: :unprocessable_entity
        end
      end

      # POST /api/v1/mfa/verify - Verify code during login (uses mfa_token)
      def verify
        result = AuthenticationService.verify_mfa(
          mfa_token: params[:mfa_token],
          code: params[:code],
          request: request
        )

        if result.success?
          set_refresh_token_cookie(result.refresh_token)
          render json: {
            user: UserSerializer.new(result.user),
            access_token: result.access_token,
            expires_in: 15.minutes.to_i
          }
        else
          render json: { error: result.error }, status: :unauthorized
        end
      end

      # DELETE /api/v1/mfa - Disable MFA
      def destroy
        result = MfaService.disable(current_user, params[:password])

        if result.success?
          render json: { message: "MFA disabled" }
        else
          render json: { error: result.error }, status: :unprocessable_entity
        end
      end

      # GET /api/v1/mfa/status - Check MFA status
      def status
        render json: {
          enabled: current_user.mfa_enabled?,
          backup_codes_remaining: current_user.mfa_credential&.backup_codes_remaining
        }
      end
    end
  end
end
```

**Purpose:** REST endpoints for MFA setup, verification, and management.

---

### 5. User Model Extension

Add MFA convenience methods.

```ruby
# Add to app/models/user.rb
class User < ApplicationRecord
  has_one :mfa_credential, dependent: :destroy

  def mfa_enabled?
    mfa_credential&.enabled? || false
  end
end
```

---

### 6. New Routes

```ruby
# Add to config/routes.rb
namespace :api do
  namespace :v1 do
    resource :mfa, only: [:destroy], controller: "mfa" do
      post :setup
      post :confirm
      post :verify
      get :status
    end
  end
end
```

---

### 7. Database Migration

```ruby
# db/migrate/XXXXXX_create_mfa_credentials.rb
class CreateMfaCredentials < ActiveRecord::Migration[8.1]
  def change
    create_table :mfa_credentials do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :otp_secret, null: false  # Encrypted by Rails
      t.boolean :enabled, null: false, default: false
      t.text :backup_codes               # Encrypted, JSON array
      t.datetime :backup_codes_generated_at
      t.datetime :verified_at

      t.timestamps
    end
  end
end
```

---

### 8. Required Gems

```ruby
# Add to Gemfile
gem "rotp", "~> 6.3"     # TOTP implementation
gem "rqrcode", "~> 2.2"  # QR code generation
```

---

## MFA Login Flow Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                     LOGIN WITH MFA                          │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  1. POST /api/v1/auth/login                                 │
│     { email, password }                                     │
│              │                                              │
│              ▼                                              │
│     ┌─────────────────┐                                     │
│     │ Password valid? │──No──► { error: "Invalid creds" }   │
│     └────────┬────────┘                                     │
│              │ Yes                                          │
│              ▼                                              │
│     ┌─────────────────┐                                     │
│     │  MFA enabled?   │──No──► Issue tokens (normal flow)   │
│     └────────┬────────┘                                     │
│              │ Yes                                          │
│              ▼                                              │
│     Return { mfa_required: true, mfa_token: "..." }         │
│                                                             │
│  2. POST /api/v1/mfa/verify                                 │
│     { mfa_token, code }                                     │
│              │                                              │
│              ▼                                              │
│     ┌─────────────────┐                                     │
│     │  Code valid?    │──No──► { error: "Invalid code" }    │
│     └────────┬────────┘                                     │
│              │ Yes                                          │
│              ▼                                              │
│     Issue access_token + refresh_token (complete login)     │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

---

## MFA Setup Flow Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                     MFA SETUP FLOW                          │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  1. POST /api/v1/mfa/setup (authenticated)                  │
│              │                                              │
│              ▼                                              │
│     Generate TOTP secret                                    │
│     Create MfaCredential (enabled: false)                   │
│              │                                              │
│              ▼                                              │
│     Return { secret, provisioning_uri, qr_code_svg }        │
│                                                             │
│  2. User scans QR code with authenticator app               │
│                                                             │
│  3. POST /api/v1/mfa/confirm                                │
│     { code: "123456" }                                      │
│              │                                              │
│              ▼                                              │
│     ┌─────────────────┐                                     │
│     │  Code valid?    │──No──► { error: "Invalid code" }    │
│     └────────┬────────┘                                     │
│              │ Yes                                          │
│              ▼                                              │
│     Set enabled: true                                       │
│     Generate backup codes                                   │
│              │                                              │
│              ▼                                              │
│     Return { backup_codes: [...] } (show once!)             │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

---

## API Endpoints Summary

| Method | Endpoint | Auth Required | Description |
|--------|----------|---------------|-------------|
| POST | `/api/v1/mfa/setup` | Yes | Start MFA enrollment, get QR code |
| POST | `/api/v1/mfa/confirm` | Yes | Confirm setup with first TOTP code |
| POST | `/api/v1/mfa/verify` | No (uses mfa_token) | Complete login with TOTP code |
| DELETE | `/api/v1/mfa` | Yes | Disable MFA (requires password) |
| GET | `/api/v1/mfa/status` | Yes | Check if MFA is enabled |

---

## Security Considerations

1. **Encrypt TOTP secrets** - Use Rails 7+ `encrypts` attribute
2. **Rate limit MFA verification** - Prevent brute force (add `rack-attack`)
3. **Backup codes** - One-time use, securely encrypted
4. **MFA token expiry** - Short-lived (5 min) to prevent session hijacking
5. **Audit logging** - Log MFA enable/disable/verify events
6. **Recovery flow** - Consider email-based recovery for lost devices

---

## Implementation Checklist

- [ ] Add gems to Gemfile (`rotp`, `rqrcode`)
- [ ] Run `bundle install`
- [ ] Generate migration for `mfa_credentials` table
- [ ] Run `rails db:migrate`
- [ ] Create `MfaCredential` model
- [ ] Create `MfaService` service
- [ ] Update `User` model with MFA association and helper
- [ ] Update `AuthenticationService` with MFA flow
- [ ] Create `MfaController`
- [ ] Add routes
- [ ] Add rate limiting for MFA endpoints
- [ ] Write tests for all MFA flows
- [ ] Update API documentation

---

## Files Summary

| Component | File | Purpose |
|-----------|------|---------|
| `MfaCredential` | `app/models/mfa_credential.rb` | Store TOTP secret & backup codes |
| `MfaService` | `app/services/mfa_service.rb` | Setup, verify, disable MFA |
| `MfaController` | `app/controllers/api/v1/mfa_controller.rb` | API endpoints |
| Migration | `db/migrate/xxx_create_mfa_credentials.rb` | Database table |
| Routes | `config/routes.rb` | MFA endpoints |
| Gems | `rotp`, `rqrcode` | TOTP + QR codes |

---

This implementation follows security best practices and integrates cleanly with the existing JWT architecture.
