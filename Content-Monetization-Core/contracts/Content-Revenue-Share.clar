;; Creator Content Monetization Platform Smart Contract
;; A decentralized platform enabling content creators to monetize digital content through
;; flexible subscription models and one-time purchases. Features include automated revenue
;; distribution, subscription lifecycle management, content access verification, tipping,
;; and bundle purchases for multiple content items.

;; Error constants - validation and authorization failures
(define-constant ERR-UNAUTHORIZED-ACCESS (err u1))
(define-constant ERR-INVALID-PRICE-CONFIG (err u2))
(define-constant ERR-ALREADY-PURCHASED (err u3))
(define-constant ERR-CONTENT-NOT-REGISTERED (err u4))
(define-constant ERR-INSUFFICIENT-BALANCE (err u5))
(define-constant ERR-SUBSCRIPTION-INACTIVE (err u6))
(define-constant ERR-INVALID-DURATION (err u7))
(define-constant ERR-INVALID-CONTENT-ID (err u8))
(define-constant ERR-INVALID-METADATA (err u9))
(define-constant ERR-INVALID-ADMIN (err u10))
(define-constant ERR-INVALID-TIP-AMOUNT (err u11))
(define-constant ERR-EMPTY-BUNDLE (err u12))
(define-constant ERR-BUNDLE-PURCHASE-FAILED (err u13))

;; Platform configuration variables
(define-data-var platform-admin principal tx-sender)
(define-data-var platform-fee-rate uint u50) ;; 5% platform commission (basis points out of 1000)

;; Content registry - stores all registered content and pricing information
(define-map content-catalog
    { content-id: uint }
    {
        creator: principal,
        price-in-stx: uint,
        creator-share-rate: uint,
        metadata-url: (string-utf8 256),
        is-subscription: bool,
        subscription-duration: uint
    }
)

;; Purchase tracking - records all user purchases and subscription status
(define-map purchase-records
    { buyer: principal, content-id: uint }
    {
        purchase-block: uint,
        expiration-block: uint,
        is-active: bool
    }
)

;; Creator earnings - tracks withdrawable balances for content creators
(define-map creator-balances
    { creator: principal }
    { withdrawable-amount: uint }
)

;; Creator tips tracking - records total tips received by each creator
(define-map creator-tips-received
    { creator: principal }
    { total-tips: uint }
)

;; Bundle discount configuration - allows creators to set discounts for bundle purchases
(define-map bundle-discounts
    { creator: principal }
    { discount-rate: uint } ;; basis points out of 1000 (e.g., 100 = 10% discount)
)

;; Calculates platform fee and creator earnings from total price
(define-private (split-payment-amounts (total-payment uint))
    (let
        (
            (platform-cut (/ (* total-payment (var-get platform-fee-rate)) u1000))
        )
        {
            platform-commission: platform-cut,
            creator-earnings: (- total-payment platform-cut)
        }
    )
)

;; Executes STX transfer from sender to recipient
(define-private (transfer-stx-tokens (transfer-amount uint) (to-address principal))
    (stx-transfer? transfer-amount tx-sender to-address)
)

;; Checks if user has active access to content based on subscription status
(define-private (has-active-access (user-address principal) (content-id uint))
    (match (map-get? purchase-records { buyer: user-address, content-id: content-id })
        purchase-data (and
            (get is-active purchase-data)
            (<= block-height (get expiration-block purchase-data))
        )
        false
    )
)

;; Calculates bundle price with discount applied
(define-private (calculate-bundle-price (creator principal) (total-price uint))
    (let
        (
            (discount-info (map-get? bundle-discounts { creator: creator }))
            (discount-rate (default-to u0 (get discount-rate discount-info)))
            (discount-amount (/ (* total-price discount-rate) u1000))
        )
        (- total-price discount-amount)
    )
)

;; Records a single content purchase in the purchase records map
(define-private (record-content-purchase (content-id uint) (content-info (tuple (creator principal) (price-in-stx uint) (creator-share-rate uint) (metadata-url (string-utf8 256)) (is-subscription bool) (subscription-duration uint))))
    (let
        (
            (current-block block-height)
        )
        (map-set purchase-records
            { buyer: tx-sender, content-id: content-id }
            {
                purchase-block: current-block,
                expiration-block: (if (get is-subscription content-info)
                    (+ current-block (get subscription-duration content-info))
                    u0),
                is-active: true
            }
        )
        true
    )
)

;; Registers new content in the platform catalog with pricing and subscription settings
(define-public (create-content-listing (content-id uint) 
                                       (price-in-stx uint) 
                                       (creator-share-rate uint) 
                                       (metadata-url (string-utf8 256)) 
                                       (is-subscription bool) 
                                       (subscription-duration uint))
    (begin
        ;; Validate content ID is non-zero
        (asserts! (> content-id u0) ERR-INVALID-CONTENT-ID)
        
        ;; Validate price is positive
        (asserts! (> price-in-stx u0) ERR-INVALID-PRICE-CONFIG)
        
        ;; Validate creator share rate is within valid range (0-100%)
        (asserts! (and (>= creator-share-rate u0) (<= creator-share-rate u1000)) ERR-INVALID-PRICE-CONFIG)
        
        ;; Validate metadata URL is not empty
        (asserts! (> (len metadata-url) u0) ERR-INVALID-METADATA)
        
        ;; Validate subscription duration if subscription is enabled
        (asserts! (or (not is-subscription) (> subscription-duration u0)) ERR-INVALID-DURATION)
        
        ;; Store content information in catalog
        (map-set content-catalog
            { content-id: content-id }
            {
                creator: tx-sender,
                price-in-stx: price-in-stx,
                creator-share-rate: creator-share-rate,
                metadata-url: metadata-url,
                is-subscription: is-subscription,
                subscription-duration: subscription-duration
            }
        )
        (ok true)
    )
)

;; Processes content purchase, handles payment distribution and access granting
(define-public (purchase-content (content-id uint))
    (let
        (
            ;; Retrieve content details from catalog
            (content-info (unwrap! (map-get? content-catalog { content-id: content-id }) ERR-CONTENT-NOT-REGISTERED))
            
            ;; Calculate payment split between platform and creator
            (payment-split (split-payment-amounts (get price-in-stx content-info)))
            
            ;; Get creator's principal address
            (creator-address (get creator content-info))
            
            ;; Record current block for purchase timestamp
            (current-block block-height)
        )
        
        ;; Validate content ID
        (asserts! (> content-id u0) ERR-INVALID-CONTENT-ID)
        
        ;; Prevent duplicate active purchases
        (asserts! (not (has-active-access tx-sender content-id)) ERR-ALREADY-PURCHASED)
        
        ;; Transfer payment to contract
        (try! (transfer-stx-tokens (get price-in-stx content-info) (as-contract tx-sender)))
        
        ;; Update creator's withdrawable balance
        (map-set creator-balances
            { creator: creator-address }
            {
                withdrawable-amount: (+ (default-to u0 
                    (get withdrawable-amount (map-get? creator-balances { creator: creator-address })))
                    (get creator-earnings payment-split))
            }
        )
        
        ;; Create purchase record with access expiration
        (map-set purchase-records
            { buyer: tx-sender, content-id: content-id }
            {
                purchase-block: current-block,
                expiration-block: (if (get is-subscription content-info)
                    (+ current-block (get subscription-duration content-info))
                    u0),
                is-active: true
            }
        )
        
        (ok true)
    )
)

;; NEW FEATURE 1: Tip Creator - Allows users to send tips directly to content creators
;; Tips bypass the platform fee and go 100% to the creator as a gesture of appreciation
(define-public (tip-creator (creator principal) (tip-amount uint))
    (begin
        ;; Validate tip amount is positive
        (asserts! (> tip-amount u0) ERR-INVALID-TIP-AMOUNT)
        
        ;; Validate creator is not zero address
        (asserts! (not (is-eq creator 'SP000000000000000000002Q6VF78)) ERR-INVALID-ADMIN)
        
        ;; Prevent self-tipping
        (asserts! (not (is-eq creator tx-sender)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Transfer tip directly to creator (no platform fee on tips)
        (try! (transfer-stx-tokens tip-amount creator))
        
        ;; Update creator's total tips received for tracking purposes
        (map-set creator-tips-received
            { creator: creator }
            {
                total-tips: (+ (default-to u0 
                    (get total-tips (map-get? creator-tips-received { creator: creator })))
                    tip-amount)
            }
        )
        
        (ok true)
    )
)

;; NEW FEATURE 2: Bundle Purchase - Allows users to purchase multiple content items at once
;; with optional discount applied by the creator. Useful for courses, series, or collections
(define-public (purchase-content-bundle (content-ids (list 20 uint)))
    (let
        (
            ;; Get the first content to identify the creator
            (first-content-id (unwrap! (element-at content-ids u0) ERR-EMPTY-BUNDLE))
            (first-content-info (unwrap! (map-get? content-catalog { content-id: first-content-id }) ERR-CONTENT-NOT-REGISTERED))
            (creator-address (get creator first-content-info))
        )
        
        ;; Validate bundle is not empty
        (asserts! (> (len content-ids) u0) ERR-EMPTY-BUNDLE)
        
        ;; Process bundle purchase by iterating through content items
        (try! (fold process-bundle-item content-ids (ok u0)))
        
        (ok true)
    )
)

;; Helper function to process each item in a bundle purchase
(define-private (process-bundle-item (content-id uint) (previous-result (response uint uint)))
    (let
        (
            ;; Retrieve content details
            (content-info (unwrap! (map-get? content-catalog { content-id: content-id }) ERR-CONTENT-NOT-REGISTERED))
            
            ;; Get creator and price information
            (creator-address (get creator content-info))
            (item-price (get price-in-stx content-info))
            
            ;; Calculate payment distribution
            (payment-split (split-payment-amounts item-price))
            
            ;; Get running total from previous iteration
            (current-total (unwrap! previous-result ERR-BUNDLE-PURCHASE-FAILED))
        )
        
        ;; Skip if user already owns this content
        (if (has-active-access tx-sender content-id)
            (ok current-total)
            (begin
                ;; Transfer payment for this item
                (try! (transfer-stx-tokens item-price (as-contract tx-sender)))
                
                ;; Update creator earnings
                (map-set creator-balances
                    { creator: creator-address }
                    {
                        withdrawable-amount: (+ (default-to u0 
                            (get withdrawable-amount (map-get? creator-balances { creator: creator-address })))
                            (get creator-earnings payment-split))
                    }
                )
                
                ;; Record the purchase
                (record-content-purchase content-id content-info)
                
                ;; Return updated total
                (ok (+ current-total item-price))
            )
        )
    )
)

;; Allows creators to set a bundle discount rate for multi-content purchases
(define-public (set-bundle-discount (discount-rate uint))
    (begin
        ;; Validate discount rate doesn't exceed 100%
        (asserts! (<= discount-rate u1000) ERR-INVALID-PRICE-CONFIG)
        
        ;; Set the bundle discount for the creator
        (map-set bundle-discounts
            { creator: tx-sender }
            { discount-rate: discount-rate }
        )
        (ok true)
    )
)

;; Allows creators to withdraw their accumulated earnings
(define-public (claim-earnings)
    (let
        (
            ;; Retrieve creator's balance information
            (balance-info (unwrap! (map-get? creator-balances { creator: tx-sender }) ERR-CONTENT-NOT-REGISTERED))
            
            ;; Get amount available for withdrawal
            (claimable-amount (get withdrawable-amount balance-info))
        )
        
        ;; Ensure there are funds to withdraw
        (asserts! (> claimable-amount u0) ERR-INSUFFICIENT-BALANCE)
        
        ;; Reset balance before transfer to prevent reentrancy attacks
        (map-set creator-balances
            { creator: tx-sender }
            { withdrawable-amount: u0 }
        )
        
        ;; Transfer earnings to creator
        (try! (transfer-stx-tokens claimable-amount tx-sender))
        (ok true)
    )
)

;; Cancels an active subscription and revokes content access
(define-public (cancel-subscription (content-id uint))
    (let
        (
            ;; Retrieve existing subscription record
            (subscription-info (unwrap! (map-get? purchase-records 
                { buyer: tx-sender, content-id: content-id }) ERR-CONTENT-NOT-REGISTERED))
        )
        
        ;; Validate content ID
        (asserts! (> content-id u0) ERR-INVALID-CONTENT-ID)
        
        ;; Ensure subscription is currently active
        (asserts! (get is-active subscription-info) ERR-CONTENT-NOT-REGISTERED)
        
        ;; Deactivate subscription immediately
        (map-set purchase-records
            { buyer: tx-sender, content-id: content-id }
            {
                purchase-block: (get purchase-block subscription-info),
                expiration-block: block-height,
                is-active: false
            }
        )
        (ok true)
    )
)

;; Retrieves complete content information from catalog
(define-read-only (get-content-details (content-id uint))
    (map-get? content-catalog { content-id: content-id })
)

;; Retrieves purchase information for a specific user and content
(define-read-only (get-purchase-details (buyer principal) (content-id uint))
    (map-get? purchase-records { buyer: buyer, content-id: content-id })
)

;; Returns the withdrawable balance for a creator
(define-read-only (get-creator-balance (creator principal))
    (default-to u0 (get withdrawable-amount (map-get? creator-balances { creator: creator })))
)

;; Returns the total tips received by a creator
(define-read-only (get-creator-tips (creator principal))
    (default-to u0 (get total-tips (map-get? creator-tips-received { creator: creator })))
)

;; Returns the bundle discount rate set by a creator
(define-read-only (get-bundle-discount-rate (creator principal))
    (default-to u0 (get discount-rate (map-get? bundle-discounts { creator: creator })))
)

;; Verifies if a user has valid access to specific content
(define-read-only (check-content-access (buyer principal) (content-id uint))
    (begin
        ;; Validate content ID
        (asserts! (> content-id u0) ERR-INVALID-CONTENT-ID)
        
        ;; Check purchase record exists and validate access
        (match (map-get? purchase-records { buyer: buyer, content-id: content-id })
            purchase-data (ok (has-active-access buyer content-id))
            ERR-CONTENT-NOT-REGISTERED
        )
    )
)

;; Updates the platform commission rate (admin only)
(define-public (set-platform-fee (new-fee-rate uint))
    (begin
        ;; Verify caller is platform administrator
        (asserts! (is-eq tx-sender (var-get platform-admin)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Validate fee rate doesn't exceed 100%
        (asserts! (<= new-fee-rate u1000) ERR-INVALID-PRICE-CONFIG)
        
        ;; Update platform fee rate
        (var-set platform-fee-rate new-fee-rate)
        (ok true)
    )
)

;; Transfers platform administration to a new address (admin only)
(define-public (transfer-admin-rights (new-admin principal))
    (begin
        ;; Verify caller is current administrator
        (asserts! (is-eq tx-sender (var-get platform-admin)) ERR-UNAUTHORIZED-ACCESS)
        
        ;; Prevent transferring to zero address
        (asserts! (not (is-eq new-admin 'SP000000000000000000002Q6VF78)) ERR-INVALID-ADMIN)
        
        ;; Update platform administrator
        (var-set platform-admin new-admin)
        (ok true)
    )
)