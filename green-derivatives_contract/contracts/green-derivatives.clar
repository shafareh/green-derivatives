;; title: green-derivatives
;; version: 1.0.0
;; summary: Complex derivative instruments based on carbon credit price movements
;; description: This contract allows users to create and trade derivative instruments
;;              tied to carbon credit prices, including futures and options contracts

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-insufficient-collateral (err u103))
(define-constant err-contract-expired (err u104))
(define-constant err-contract-not-expired (err u105))
(define-constant err-already-settled (err u106))
(define-constant err-unauthorized (err u107))
(define-constant err-invalid-strike-price (err u108))
(define-constant err-invalid-expiry (err u109))

;; Minimum collateral ratio (150%)
(define-constant min-collateral-ratio u150)

;; data vars
;;
(define-data-var carbon-price uint u100) ;; Price in micro-STX per carbon credit
(define-data-var contract-nonce uint u0)
(define-data-var oracle-address principal contract-owner)

;; data maps
;;

;; Derivative contracts (futures and options)
(define-map derivative-contracts
  uint
  {
    creator: principal,
    contract-type: (string-ascii 10), ;; "future" or "call" or "put"
    strike-price: uint,
    expiry-block: uint,
    collateral: uint,
    size: uint, ;; Number of carbon credits
    counterparty: (optional principal),
    settled: bool,
    settlement-price: uint
  }
)

;; User positions
(define-map user-positions
  { user: principal, contract-id: uint }
  {
    position-type: (string-ascii 10), ;; "long" or "short"
    entry-price: uint,
    size: uint
  }
)

;; User collateral balances
(define-map collateral-balances
  principal
  uint
)

;; Price history for settlement
(define-map price-history
  uint ;; block height
  uint ;; price at that block
)

;; public functions
;;

;; Update carbon credit price (oracle function)
(define-public (update-carbon-price (new-price uint))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-address)) err-unauthorized)
    (asserts! (> new-price u0) err-invalid-amount)
    (var-set carbon-price new-price)
    (map-set price-history stacks-block-height new-price)
    (ok new-price)
  )
)

;; Set oracle address
(define-public (set-oracle (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-address new-oracle)
    (ok true)
  )
)

;; Deposit collateral
(define-public (deposit-collateral (amount uint))
  (let
    (
      (current-balance (default-to u0 (map-get? collateral-balances tx-sender)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set collateral-balances tx-sender (+ current-balance amount))
    (ok (+ current-balance amount))
  )
)

;; Withdraw collateral
(define-public (withdraw-collateral (amount uint))
  (let
    (
      (current-balance (default-to u0 (map-get? collateral-balances tx-sender)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-balance amount) err-insufficient-collateral)
    (map-set collateral-balances tx-sender (- current-balance amount))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (ok (- current-balance amount))
  )
)

;; Create a derivative contract
(define-public (create-derivative
    (contract-type (string-ascii 10))
    (strike-price uint)
    (expiry-block uint)
    (collateral-amount uint)
    (size uint))
  (let
    (
      (contract-id (var-get contract-nonce))
      (current-balance (default-to u0 (map-get? collateral-balances tx-sender)))
      (required-collateral (/ (* strike-price size min-collateral-ratio) u100))
    )
    (asserts! (> strike-price u0) err-invalid-strike-price)
    (asserts! (> expiry-block stacks-block-height) err-invalid-expiry)
    (asserts! (>= collateral-amount required-collateral) err-insufficient-collateral)
    (asserts! (>= current-balance collateral-amount) err-insufficient-collateral)

    ;; Deduct collateral from user's balance
    (map-set collateral-balances tx-sender (- current-balance collateral-amount))

    ;; Create the derivative contract
    (map-set derivative-contracts contract-id {
      creator: tx-sender,
      contract-type: contract-type,
      strike-price: strike-price,
      expiry-block: expiry-block,
      collateral: collateral-amount,
      size: size,
      counterparty: none,
      settled: false,
      settlement-price: u0
    })

    ;; Record user position
    (map-set user-positions
      { user: tx-sender, contract-id: contract-id }
      {
        position-type: "short",
        entry-price: strike-price,
        size: size
      }
    )

    (var-set contract-nonce (+ contract-id u1))
    (ok contract-id)
  )
)

;; Take the opposite side of a derivative contract
(define-public (take-position (contract-id uint) (collateral-amount uint))
  (let
    (
      (contract (unwrap! (map-get? derivative-contracts contract-id) err-not-found))
      (current-balance (default-to u0 (map-get? collateral-balances tx-sender)))
      (required-collateral (/ (* (get strike-price contract) (get size contract) min-collateral-ratio) u100))
    )
    (asserts! (is-none (get counterparty contract)) err-unauthorized)
    (asserts! (>= collateral-amount required-collateral) err-insufficient-collateral)
    (asserts! (>= current-balance collateral-amount) err-insufficient-collateral)
    (asserts! (< stacks-block-height (get expiry-block contract)) err-contract-expired)

    ;; Deduct collateral from user's balance
    (map-set collateral-balances tx-sender (- current-balance collateral-amount))

    ;; Update contract with counterparty
    (map-set derivative-contracts contract-id
      (merge contract {
        counterparty: (some tx-sender),
        collateral: (+ (get collateral contract) collateral-amount)
      })
    )

    ;; Record user position
    (map-set user-positions
      { user: tx-sender, contract-id: contract-id }
      {
        position-type: "long",
        entry-price: (get strike-price contract),
        size: (get size contract)
      }
    )

    (ok true)
  )
)

;; Settle a derivative contract at expiry
(define-public (settle-contract (contract-id uint))
  (let
    (
      (contract (unwrap! (map-get? derivative-contracts contract-id) err-not-found))
      (settlement-price (var-get carbon-price))
      (creator (get creator contract))
      (counterparty-opt (get counterparty contract))
    )
    (asserts! (>= stacks-block-height (get expiry-block contract)) err-contract-not-expired)
    (asserts! (not (get settled contract)) err-already-settled)

    (match counterparty-opt
      counterparty
        (let
          (
            (price-diff (if (> settlement-price (get strike-price contract))
                          (- settlement-price (get strike-price contract))
                          (- (get strike-price contract) settlement-price)))
            (settlement-amount (* price-diff (get size contract)))
            (total-collateral (get collateral contract))
            (creator-payout u0)
            (counterparty-payout u0)
          )
          ;; Calculate payouts based on contract type and price movement
          (if (is-eq (get contract-type contract) "future")
            (if (> settlement-price (get strike-price contract))
              ;; Price increased - long (counterparty) wins
              (begin
                (let
                  (
                    (cp-payout (+ (/ total-collateral u2) (if (> settlement-amount (/ total-collateral u2))
                                                              (/ total-collateral u2)
                                                              settlement-amount)))
                    (cr-payout (- total-collateral cp-payout))
                  )
                  ;; Return collateral to users
                  (map-set collateral-balances counterparty
                    (+ (default-to u0 (map-get? collateral-balances counterparty)) cp-payout))
                  (map-set collateral-balances creator
                    (+ (default-to u0 (map-get? collateral-balances creator)) cr-payout))
                )
              )
              ;; Price decreased or stayed same - short (creator) wins
              (begin
                (let
                  (
                    (cr-payout (+ (/ total-collateral u2) (if (> settlement-amount (/ total-collateral u2))
                                                              (/ total-collateral u2)
                                                              settlement-amount)))
                    (cp-payout (- total-collateral cr-payout))
                  )
                  (map-set collateral-balances creator
                    (+ (default-to u0 (map-get? collateral-balances creator)) cr-payout))
                  (map-set collateral-balances counterparty
                    (+ (default-to u0 (map-get? collateral-balances counterparty)) cp-payout))
                )
              )
            )
            ;; Handle options (call/put) settlement here
            true
          )

          ;; Mark contract as settled
          (map-set derivative-contracts contract-id
            (merge contract { settled: true, settlement-price: settlement-price }))
          (ok true)
        )
      ;; No counterparty - return collateral to creator
      (begin
        (map-set collateral-balances creator
          (+ (default-to u0 (map-get? collateral-balances creator)) (get collateral contract)))
        (map-set derivative-contracts contract-id
          (merge contract { settled: true, settlement-price: settlement-price }))
        (ok true)
      )
    )
  )
)

;; read only functions
;;

;; Get current carbon price
(define-read-only (get-carbon-price)
  (ok (var-get carbon-price))
)

;; Get derivative contract details
(define-read-only (get-derivative-contract (contract-id uint))
  (ok (map-get? derivative-contracts contract-id))
)

;; Get user position
(define-read-only (get-user-position (user principal) (contract-id uint))
  (ok (map-get? user-positions { user: user, contract-id: contract-id }))
)

;; Get user collateral balance
(define-read-only (get-collateral-balance (user principal))
  (ok (default-to u0 (map-get? collateral-balances user)))
)

;; Get historical price
(define-read-only (get-historical-price (block-height-value uint))
  (ok (map-get? price-history block-height-value))
)

;; Calculate required collateral for a contract
(define-read-only (calculate-required-collateral (strike-price uint) (size uint))
  (ok (/ (* strike-price size min-collateral-ratio) u100))
)

;; Get contract nonce (next contract ID)
(define-read-only (get-contract-nonce)
  (ok (var-get contract-nonce))
)

;; private functions
;;
