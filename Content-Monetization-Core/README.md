# Creator Content Monetization Platform

## Overview

A decentralized smart contract platform built on Stacks blockchain that enables content creators to monetize their digital content through flexible subscription models and one-time purchases. The platform features automated revenue distribution, subscription lifecycle management, content access verification, direct creator tipping, and bundle purchases.

## Features

### Core Functionality

- **Content Registration**: Creators can register digital content with customizable pricing and metadata
- **Purchase Management**: Support for both one-time purchases and subscription-based access
- **Automated Revenue Distribution**: Transparent payment splitting between creators and platform
- **Subscription Lifecycle**: Automated expiration tracking and cancellation capabilities
- **Access Verification**: Built-in system to verify user access rights to content

### Advanced Features

- **Creator Tipping**: Direct peer-to-peer tipping system with 100% going to creators (no platform fees)
- **Bundle Purchases**: Multi-content purchase capability with optional creator-defined discounts
- **Earnings Management**: Secure withdrawal system for creator earnings
- **Flexible Pricing**: Support for different creator revenue share rates

## Technical Specifications

### Platform Configuration

- **Platform Fee**: 5% default commission (configurable by admin)
- **Fee Structure**: Calculated in basis points (50 out of 1000 = 5%)
- **Maximum Bundle Size**: 20 content items per transaction
- **Access Model**: Block-height based expiration system

### Data Structures

#### Content Catalog
Stores registered content with the following attributes:
- Creator principal address
- Price in STX
- Creator share rate
- Metadata URL
- Subscription status
- Subscription duration (in blocks)

#### Purchase Records
Tracks user purchases including:
- Purchase block height
- Expiration block height
- Active status

#### Creator Balances
Maintains withdrawable earnings for each creator

#### Creator Tips
Tracks total tips received by creators

#### Bundle Discounts
Stores discount rates for bundle purchases per creator

## Public Functions

### Content Management

#### create-content-listing
```clarity
(create-content-listing 
  (content-id uint) 
  (price-in-stx uint) 
  (creator-share-rate uint) 
  (metadata-url (string-utf8 256)) 
  (is-subscription bool) 
  (subscription-duration uint))
```
Registers new content in the platform catalog with pricing and subscription settings.

**Parameters:**
- content-id: Unique identifier for the content (must be > 0)
- price-in-stx: Price in microSTX (must be > 0)
- creator-share-rate: Creator's revenue share in basis points (0-1000)
- metadata-url: URI to content metadata (must not be empty)
- is-subscription: Whether content uses subscription model
- subscription-duration: Duration in blocks (required if subscription enabled)

**Returns:** `(ok true)` on success

### Purchasing

#### purchase-content
```clarity
(purchase-content (content-id uint))
```
Processes content purchase, handles payment distribution, and grants access.

**Validations:**
- Content must exist in catalog
- User cannot have active access already
- Payment must be sufficient

**Returns:** `(ok true)` on success

#### purchase-content-bundle
```clarity
(purchase-content-bundle (content-ids (list 20 uint)))
```
Purchases multiple content items in a single transaction with optional creator discount.

**Parameters:**
- content-ids: List of content IDs to purchase (max 20 items)

**Features:**
- Skips already-owned content
- Applies bundle discount if set by creator
- Processes each item individually

**Returns:** `(ok true)` on success

### Tipping

#### tip-creator
```clarity
(tip-creator (creator principal) (tip-amount uint))
```
Sends a direct tip to a content creator with no platform fees.

**Parameters:**
- creator: Principal address of the creator
- tip-amount: Amount in microSTX (must be > 0)

**Restrictions:**
- Cannot tip yourself
- Creator address cannot be zero address

**Returns:** `(ok true)` on success

### Subscription Management

#### cancel-subscription
```clarity
(cancel-subscription (content-id uint))
```
Cancels an active subscription and immediately revokes content access.

**Returns:** `(ok true)` on success

### Financial Operations

#### claim-earnings
```clarity
(claim-earnings)
```
Allows creators to withdraw their accumulated earnings from sales.

**Security:** Implements checks-effects-interactions pattern to prevent reentrancy

**Returns:** `(ok true)` on success

#### set-bundle-discount
```clarity
(set-bundle-discount (discount-rate uint))
```
Sets a discount rate for bundle purchases of creator's content.

**Parameters:**
- discount-rate: Discount in basis points (0-1000, where 100 = 10%)

**Returns:** `(ok true)` on success

### Admin Functions

#### set-platform-fee
```clarity
(set-platform-fee (new-fee-rate uint))
```
Updates the platform commission rate (admin only).

**Parameters:**
- new-fee-rate: New fee rate in basis points (0-1000)

**Returns:** `(ok true)` on success

#### transfer-admin-rights
```clarity
(transfer-admin-rights (new-admin principal))
```
Transfers platform administration to a new address (admin only).

**Returns:** `(ok true)` on success

## Read-Only Functions

### get-content-details
Returns complete content information from catalog.
```clarity
(get-content-details (content-id uint))
```

### get-purchase-details
Returns purchase information for a specific user and content.
```clarity
(get-purchase-details (buyer principal) (content-id uint))
```

### get-creator-balance
Returns the withdrawable balance for a creator.
```clarity
(get-creator-balance (creator principal))
```

### get-creator-tips
Returns the total tips received by a creator.
```clarity
(get-creator-tips (creator principal))
```

### get-bundle-discount-rate
Returns the bundle discount rate set by a creator.
```clarity
(get-bundle-discount-rate (creator principal))
```

### check-content-access
Verifies if a user has valid access to specific content.
```clarity
(check-content-access (buyer principal) (content-id uint))
```

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1 | ERR-UNAUTHORIZED-ACCESS | Unauthorized access attempt |
| u2 | ERR-INVALID-PRICE-CONFIG | Invalid price configuration |
| u3 | ERR-ALREADY-PURCHASED | Content already purchased |
| u4 | ERR-CONTENT-NOT-REGISTERED | Content not found in catalog |
| u5 | ERR-INSUFFICIENT-BALANCE | Insufficient balance for operation |
| u6 | ERR-SUBSCRIPTION-INACTIVE | Subscription is not active |
| u7 | ERR-INVALID-DURATION | Invalid subscription duration |
| u8 | ERR-INVALID-CONTENT-ID | Invalid content identifier |
| u9 | ERR-INVALID-METADATA | Invalid metadata provided |
| u10 | ERR-INVALID-ADMIN | Invalid admin address |
| u11 | ERR-INVALID-TIP-AMOUNT | Invalid tip amount |
| u12 | ERR-EMPTY-BUNDLE | Bundle contains no items |
| u13 | ERR-BUNDLE-PURCHASE-FAILED | Bundle purchase operation failed |

## Usage Examples

### Registering Content

```clarity
(contract-call? .creator-platform create-content-listing
  u1                    ;; content-id
  u1000000             ;; price (1 STX)
  u950                 ;; creator gets 95%
  u"ipfs://metadata"   ;; metadata URL
  false                ;; not a subscription
  u0                   ;; no duration needed
)
```

### Creating a Subscription

```clarity
(contract-call? .creator-platform create-content-listing
  u2                    ;; content-id
  u500000              ;; price (0.5 STX)
  u950                 ;; creator gets 95%
  u"ipfs://metadata"   ;; metadata URL
  true                 ;; is subscription
  u4320                ;; 30 days (~4320 blocks)
)
```

### Purchasing Content

```clarity
(contract-call? .creator-platform purchase-content u1)
```

### Tipping a Creator

```clarity
(contract-call? .creator-platform tip-creator 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; creator address
  u100000                                        ;; 0.1 STX tip
)
```

### Bundle Purchase

```clarity
(contract-call? .creator-platform purchase-content-bundle 
  (list u1 u2 u3)  ;; purchase three items
)
```

### Setting Bundle Discount

```clarity
(contract-call? .creator-platform set-bundle-discount u100)  ;; 10% discount
```

## Security Considerations

- **Reentrancy Protection**: Balance reset before transfers in withdrawal functions
- **Access Control**: Admin functions restricted to platform administrator
- **Validation**: Comprehensive input validation on all public functions
- **Zero Address Prevention**: Checks against transfer to zero address
- **Duplicate Purchase Prevention**: Cannot purchase already-owned content

## Development and Deployment

### Prerequisites
- Stacks blockchain node or testnet access
- Clarity CLI tools
- STX tokens for deployment and testing