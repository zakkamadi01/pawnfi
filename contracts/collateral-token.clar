;; Collateral Token Contract for PawnFi
;; A fungible token that can be used as collateral in the pawnshop

;; Define the token
(define-fungible-token collateral-token)

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_OWNER_ONLY (err u100))
(define-constant ERR_NOT_TOKEN_OWNER (err u101))
(define-constant ERR_INSUFFICIENT_BALANCE (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))

;; Data Variables
(define-data-var token-name (string-ascii 32) "Collateral Token")
(define-data-var token-symbol (string-ascii 10) "COLL")
(define-data-var token-uri (optional (string-utf8 256)) none)
(define-data-var token-decimals uint u6)

;; Token metadata functions
(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-balance (who principal))
  (ok (ft-get-balance collateral-token who))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply collateral-token))
)

(define-read-only (get-token-uri)
  (ok (var-get token-uri))
)

;; Transfer function
(define-public (transfer (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq from tx-sender) (is-eq from contract-caller)) ERR_NOT_TOKEN_OWNER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (ft-transfer? collateral-token amount from to))
    (match memo to-print (print to-print) 0x)
    (ok true)
  )
)

;; Mint function - only contract owner can mint
(define-public (mint (amount uint) (to principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_OWNER_ONLY)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (ft-mint? collateral-token amount to)
  )
)

;; Burn function - token holders can burn their own tokens
(define-public (burn (amount uint) (from principal))
  (begin
    (asserts! (or (is-eq from tx-sender) (is-eq from contract-caller)) ERR_NOT_TOKEN_OWNER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (ft-burn? collateral-token amount from)
  )
)

;; Set token URI - only owner
(define-public (set-token-uri (value (string-utf8 256)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_OWNER_ONLY)
    (var-set token-uri (some value))
    (ok true)
  )
)

;; Helper function to check if caller is owner
(define-read-only (is-owner (caller principal))
  (is-eq caller CONTRACT_OWNER)
)

;; Get contract owner
(define-read-only (get-owner)
  CONTRACT_OWNER
)

;; Initialize with some tokens for testing
(define-private (initialize)
  (ft-mint? collateral-token u1000000000 CONTRACT_OWNER)
)

;; Additional utility functions and features

;; Batch transfer function - transfer to multiple recipients
(define-public (batch-transfer (transfers (list 50 {to: principal, amount: uint, memo: (optional (buff 34))})))
  (begin
    (asserts! (> (len transfers) u0) ERR_INVALID_AMOUNT)
    (try! (fold batch-transfer-helper transfers (ok true)))
    (ok true)
  )
)

;; Helper function for batch transfer
(define-private (batch-transfer-helper (transfer-data {to: principal, amount: uint, memo: (optional (buff 34))}) (previous (response bool uint)))
  (begin
    (try! previous)
    (try! (transfer (get amount transfer-data) tx-sender (get to transfer-data) (get memo transfer-data)))
    (ok true)
  )
)

;; Allow/deny spending (for future contract integration)
(define-map allowances 
  {owner: principal, spender: principal} 
  {amount: uint}
)

;; Approve spending allowance
(define-public (approve (spender principal) (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (map-set allowances {owner: tx-sender, spender: spender} {amount: amount})
    (print {event: "approval", owner: tx-sender, spender: spender, amount: amount})
    (ok true)
  )
)

;; Transfer from approved allowance
(define-public (transfer-from (owner principal) (recipient principal) (amount uint) (memo (optional (buff 34))))
  (let
    (
      (allowance (default-to u0 (get amount (map-get? allowances {owner: owner, spender: tx-sender}))))
    )
    (asserts! (>= allowance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Update allowance
    (map-set allowances 
      {owner: owner, spender: tx-sender} 
      {amount: (- allowance amount)}
    )
    
    ;; Transfer tokens
    (try! (ft-transfer? collateral-token amount owner recipient))
    (match memo to-print (print to-print) 0x)
    (ok true)
  )
)

;; Get allowance amount
(define-read-only (get-allowance (owner principal) (spender principal))
  (ok (default-to u0 (get amount (map-get? allowances {owner: owner, spender: spender}))))
)

;; Increase allowance
(define-public (increase-allowance (spender principal) (increment uint))
  (let
    (
      (current-allowance (default-to u0 (get amount (map-get? allowances {owner: tx-sender, spender: spender}))))
      (new-allowance (+ current-allowance increment))
    )
    (asserts! (> increment u0) ERR_INVALID_AMOUNT)
    (map-set allowances {owner: tx-sender, spender: spender} {amount: new-allowance})
    (print {event: "allowance-increased", owner: tx-sender, spender: spender, increment: increment})
    (ok true)
  )
)

;; Decrease allowance
(define-public (decrease-allowance (spender principal) (decrement uint))
  (let
    (
      (current-allowance (default-to u0 (get amount (map-get? allowances {owner: tx-sender, spender: spender}))))
      (new-allowance (if (>= current-allowance decrement) (- current-allowance decrement) u0))
    )
    (asserts! (> decrement u0) ERR_INVALID_AMOUNT)
    (map-set allowances {owner: tx-sender, spender: spender} {amount: new-allowance})
    (print {event: "allowance-decreased", owner: tx-sender, spender: spender, decrement: decrement})
    (ok true)
  )
)

;; Token holder information tracking
(define-map holder-info
  {holder: principal}
  {
    first-received-block: uint,
    total-received: uint,
    total-sent: uint
  }
)

;; Update holder info on transfers
(define-private (update-holder-info (holder principal) (amount uint) (is-receiving bool))
  (let
    (
      (current-info (default-to 
        {first-received-block: stacks-block-height, total-received: u0, total-sent: u0} 
        (map-get? holder-info {holder: holder})
      ))
      (updated-info 
        (if is-receiving
          (merge current-info {total-received: (+ (get total-received current-info) amount)})
          (merge current-info {total-sent: (+ (get total-sent current-info) amount)})
        )
      )
    )
    (map-set holder-info {holder: holder} updated-info)
  )
)

;; Get holder information
(define-read-only (get-holder-info (holder principal))
  (map-get? holder-info {holder: holder})
)

;; Enhanced transfer with holder tracking
(define-public (transfer-tracked (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq from tx-sender) (is-eq from contract-caller)) ERR_NOT_TOKEN_OWNER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Update holder tracking
    (update-holder-info from amount false)
    (update-holder-info to amount true)
    
    ;; Perform transfer
    (try! (ft-transfer? collateral-token amount from to))
    (match memo to-print (print to-print) 0x)
    (ok true)
  )
)

;; Pause/unpause functionality (owner only)
(define-data-var contract-paused bool false)

;; Pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_OWNER_ONLY)
    (var-set contract-paused true)
    (print {event: "contract-paused"})
    (ok true)
  )
)

;; Unpause contract
(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_OWNER_ONLY)
    (var-set contract-paused false)
    (print {event: "contract-unpaused"})
    (ok true)
  )
)

;; Check if contract is paused
(define-read-only (is-paused)
  (var-get contract-paused)
)

;; Emergency functions
(define-constant ERR_CONTRACT_PAUSED (err u104))

;; Enhanced mint with pause check
(define-public (mint-when-active (amount uint) (to principal))
  (begin
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_OWNER_ONLY)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (update-holder-info to amount true)
    (ft-mint? collateral-token amount to)
  )
)

;; Enhanced burn with pause check
(define-public (burn-when-active (amount uint) (from principal))
  (begin
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (or (is-eq from tx-sender) (is-eq from contract-caller)) ERR_NOT_TOKEN_OWNER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (update-holder-info from amount false)
    (ft-burn? collateral-token amount from)
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-supply: (ft-get-supply collateral-token),
    is-paused: (var-get contract-paused),
    owner: CONTRACT_OWNER,
    name: (var-get token-name),
    symbol: (var-get token-symbol),
    decimals: (var-get token-decimals)
  }
)

;; Call initialization
(initialize)
