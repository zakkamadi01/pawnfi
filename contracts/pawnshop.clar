;; PawnShop Contract for PawnFi
;; Digital pawnshop enabling loans with token collateral

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_OWNER_ONLY (err u200))
(define-constant ERR_LOAN_NOT_FOUND (err u201))
(define-constant ERR_LOAN_ALREADY_REPAID (err u202))
(define-constant ERR_LOAN_NOT_EXPIRED (err u203))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u204))
(define-constant ERR_INVALID_AMOUNT (err u205))
(define-constant ERR_LOAN_ACTIVE (err u206))
(define-constant ERR_UNAUTHORIZED (err u207))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u208))
(define-constant ERR_LOAN_EXPIRED (err u209))

;; Loan parameters
(define-constant COLLATERAL_RATIO u150) ;; 150% collateral required
(define-constant INTEREST_RATE u10) ;; 10% annual interest
(define-constant BLOCKS_PER_YEAR u52560) ;; Approximate blocks in a year
(define-constant DEFAULT_LOAN_DURATION u432000) ;; ~30 days in blocks
(define-constant MIN_LOAN_AMOUNT u1000000) ;; 1 STX minimum
(define-constant MAX_LOAN_AMOUNT u1000000000) ;; 1000 STX maximum

;; Data Variables
(define-data-var next-loan-id uint u1)
(define-data-var total-loans uint u0)
(define-data-var total-active-loans uint u0)
(define-data-var total-collateral-held uint u0)

;; Loan data structure
(define-map loans
  { loan-id: uint }
  {
    borrower: principal,
    loan-amount: uint,
    collateral-amount: uint,
    interest-rate: uint,
    start-block: uint,
    duration-blocks: uint,
    status: (string-ascii 20),
    repaid-at-block: (optional uint)
  }
)

;; User loan tracking
(define-map user-loans
  { user: principal }
  { active-loan-ids: (list 50 uint) }
)

;; Liquidated collateral tracking
(define-map liquidated-collateral
  { loan-id: uint }
  { amount: uint, liquidated-at-block: uint }
)

;; Create a new loan
(define-public (create-loan (loan-amount uint) (collateral-amount uint) (duration-blocks uint))
  (let
    (
      (loan-id (var-get next-loan-id))
      (required-collateral (/ (* loan-amount COLLATERAL_RATIO) u100))
      (actual-duration (if (> duration-blocks u0) duration-blocks DEFAULT_LOAN_DURATION))
    )
    ;; Validate inputs
    (asserts! (>= loan-amount MIN_LOAN_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (<= loan-amount MAX_LOAN_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (>= collateral-amount required-collateral) ERR_INSUFFICIENT_COLLATERAL)
    
    ;; Transfer collateral from borrower to contract
    (try! (contract-call? .collateral-token transfer collateral-amount tx-sender (as-contract tx-sender) none))
    
    ;; Note: In a production system, STX would be transferred from contract reserves
    ;; For this demo, we'll just record the loan
    
    ;; Create loan record
    (map-set loans
      { loan-id: loan-id }
      {
        borrower: tx-sender,
        loan-amount: loan-amount,
        collateral-amount: collateral-amount,
        interest-rate: INTEREST_RATE,
        start-block: stacks-block-height,
        duration-blocks: actual-duration,
        status: "active",
        repaid-at-block: none
      }
    )
    
    ;; Update tracking variables
    (var-set next-loan-id (+ loan-id u1))
    (var-set total-loans (+ (var-get total-loans) u1))
    (var-set total-active-loans (+ (var-get total-active-loans) u1))
    (var-set total-collateral-held (+ (var-get total-collateral-held) collateral-amount))
    
    ;; Add to user's loan list
    (update-user-loans tx-sender loan-id)
    
    (print { event: "loan-created", loan-id: loan-id, borrower: tx-sender, amount: loan-amount })
    (ok loan-id)
  )
)

;; Repay loan and reclaim collateral
(define-public (repay-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (repayment-amount (unwrap! (calculate-repayment-amount loan-id) ERR_LOAN_NOT_FOUND))
    )
    ;; Validate loan can be repaid
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_ALREADY_REPAID)
    (asserts! (is-eq (get borrower loan) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (<= stacks-block-height (+ (get start-block loan) (get duration-blocks loan))) ERR_LOAN_EXPIRED)
    
    ;; Transfer repayment from borrower to contract
    (try! (stx-transfer? repayment-amount tx-sender (as-contract tx-sender)))
    
    ;; Return collateral to borrower
    (try! (as-contract (contract-call? .collateral-token transfer (get collateral-amount loan) tx-sender (get borrower loan) none)))
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: "repaid", repaid-at-block: (some stacks-block-height) })
    )
    
    ;; Update tracking variables
    (var-set total-active-loans (- (var-get total-active-loans) u1))
    (var-set total-collateral-held (- (var-get total-collateral-held) (get collateral-amount loan)))
    
    (print { event: "loan-repaid", loan-id: loan-id, borrower: tx-sender, amount: repayment-amount })
    (ok true)
  )
)

;; Liquidate expired loan
(define-public (liquidate-loan (loan-id uint))
  (let
    (
      (loan (unwrap! (map-get? loans { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
      (expiry-block (+ (get start-block loan) (get duration-blocks loan)))
    )
    ;; Validate loan can be liquidated
    (asserts! (is-eq (get status loan) "active") ERR_LOAN_ALREADY_REPAID)
    (asserts! (> stacks-block-height expiry-block) ERR_LOAN_NOT_EXPIRED)
    
    ;; Update loan status
    (map-set loans
      { loan-id: loan-id }
      (merge loan { status: "liquidated", repaid-at-block: (some stacks-block-height) })
    )
    
    ;; Record liquidated collateral
    (map-set liquidated-collateral
      { loan-id: loan-id }
      { amount: (get collateral-amount loan), liquidated-at-block: stacks-block-height }
    )
    
    ;; Update tracking variables
    (var-set total-active-loans (- (var-get total-active-loans) u1))
    
    (print { event: "loan-liquidated", loan-id: loan-id, borrower: (get borrower loan), collateral: (get collateral-amount loan) })
    (ok true)
  )
)

;; Owner claims liquidated collateral
(define-public (claim-liquidated-collateral (loan-id uint))
  (let
    (
      (liquidated (unwrap! (map-get? liquidated-collateral { loan-id: loan-id }) ERR_LOAN_NOT_FOUND))
    )
    ;; Only owner can claim
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_OWNER_ONLY)
    
    ;; Transfer collateral to owner
    (try! (as-contract (contract-call? .collateral-token transfer (get amount liquidated) tx-sender CONTRACT_OWNER none)))
    
    ;; Update tracking
    (var-set total-collateral-held (- (var-get total-collateral-held) (get amount liquidated)))
    
    ;; Remove from liquidated tracking
    (map-delete liquidated-collateral { loan-id: loan-id })
    
    (print { event: "collateral-claimed", loan-id: loan-id, amount: (get amount liquidated) })
    (ok true)
  )
)

;; Helper function to update user loans
(define-private (update-user-loans (user principal) (loan-id uint))
  (let
    (
      (current-loans (default-to { active-loan-ids: (list) } (map-get? user-loans { user: user })))
    )
    (match (as-max-len? (append (get active-loan-ids current-loans) loan-id) u50)
      new-loan-list
      (begin
        (map-set user-loans
          { user: user }
          { active-loan-ids: new-loan-list }
        )
        true
      )
      ;; If list is too long, just return true (ignore the update)
      true
    )
  )
)

;; Read-only functions

;; Get loan details
(define-read-only (get-loan (loan-id uint))
  (map-get? loans { loan-id: loan-id })
)

;; Calculate repayment amount with interest
(define-read-only (calculate-repayment-amount (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan
    (let
      (
        (principal-amount (get loan-amount loan))
        (blocks-elapsed (- stacks-block-height (get start-block loan)))
        (interest-amount (/ (* (* principal-amount (get interest-rate loan)) blocks-elapsed) (* BLOCKS_PER_YEAR u100)))
      )
      (ok (+ principal-amount interest-amount))
    )
    (err ERR_LOAN_NOT_FOUND)
  )
)

;; Check loan status
(define-read-only (get-loan-status (loan-id uint))
  (match (map-get? loans { loan-id: loan-id })
    loan
    (let
      (
        (expiry-block (+ (get start-block loan) (get duration-blocks loan)))
        (is-expired (> stacks-block-height expiry-block))
      )
      (ok {
        status: (get status loan),
        is-expired: is-expired,
        blocks-remaining: (if is-expired u0 (- expiry-block stacks-block-height)),
        expiry-block: expiry-block
      })
    )
    (err ERR_LOAN_NOT_FOUND)
  )
)

;; Get user's active loans
(define-read-only (get-user-loans (user principal))
  (default-to { active-loan-ids: (list) } (map-get? user-loans { user: user }))
)

;; Get total loans count
(define-read-only (get-total-loans)
  (var-get total-loans)
)

;; Get active loans count
(define-read-only (get-active-loans-count)
  (var-get total-active-loans)
)

;; Get total collateral held
(define-read-only (get-total-collateral-held)
  (var-get total-collateral-held)
)

;; Get contract owner
(define-read-only (get-owner)
  CONTRACT_OWNER
)

;; Get liquidated collateral info
(define-read-only (get-liquidated-collateral (loan-id uint))
  (map-get? liquidated-collateral { loan-id: loan-id })
)
