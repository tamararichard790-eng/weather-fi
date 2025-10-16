;; weather-pool
;; Main contract for WeatherFi - manages farmer insurance pools for weather risk sharing
;; Farmers can join pools, contribute funds, and receive payouts for weather damage

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-POOL-CLOSED (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-CLAIM-EXISTS (err u106))
(define-constant ERR-CLAIM-EXPIRED (err u107))
(define-constant ERR-UNAUTHORIZED (err u108))
(define-constant ERR-POOL-ACTIVE (err u109))
(define-constant ERR-INVALID-LOCATION (err u110))

;; Minimum contribution amount (1000 microSTX = 0.001 STX)
(define-constant MIN-CONTRIBUTION u1000)
;; Maximum payout percentage of total contribution
(define-constant MAX-PAYOUT-PERCENTAGE u200)
;; Claim window in blocks (approximately 7 days)
(define-constant CLAIM-WINDOW u1008)
;; Pool season length in blocks (approximately 6 months)
(define-constant SEASON-LENGTH u26280)

;; Data structures
(define-map pools
  { pool-id: uint }
  {
    name: (string-ascii 50),
    region: (string-ascii 30),
    total-funds: uint,
    member-count: uint,
    created-at: uint,
    season-end: uint,
    is-active: bool,
    min-contribution: uint
  }
)

(define-map pool-members
  { pool-id: uint, farmer: principal }
  {
    contribution: uint,
    location: (string-ascii 30),
    crop-type: (string-ascii 20),
    joined-at: uint,
    total-claims: uint,
    is-active: bool
  }
)

(define-map weather-claims
  { claim-id: uint }
  {
    pool-id: uint,
    claimant: principal,
    event-type: (string-ascii 20),
    severity: uint,
    location: (string-ascii 30),
    submitted-at: uint,
    amount-requested: uint,
    amount-approved: uint,
    status: (string-ascii 10),
    processed-at: (optional uint)
  }
)

(define-map farmer-pool-membership
  { farmer: principal }
  { pool-ids: (list 10 uint) }
)

;; Variables
(define-data-var next-pool-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-pools uint u0)
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)

;; Pool Management Functions
(define-public (create-pool (name (string-ascii 50)) (region (string-ascii 30)) (min-contribution uint))
  (let (
    (pool-id (var-get next-pool-id))
    (current-block stacks-block-height)
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (>= min-contribution MIN-CONTRIBUTION) ERR-INVALID-AMOUNT)
    
    (map-set pools
      { pool-id: pool-id }
      {
        name: name,
        region: region,
        total-funds: u0,
        member-count: u0,
        created-at: current-block,
        season-end: (+ current-block SEASON-LENGTH),
        is-active: true,
        min-contribution: min-contribution
      }
    )
    
    (var-set next-pool-id (+ pool-id u1))
    (var-set total-pools (+ (var-get total-pools) u1))
    (ok pool-id)
  )
)

(define-public (join-pool (pool-id uint) (location (string-ascii 30)) (crop-type (string-ascii 20)) (contribution uint))
  (let (
    (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-NOT-FOUND))
    (current-block stacks-block-height)
    (farmer tx-sender)
  )
    (asserts! (get is-active pool) ERR-POOL-CLOSED)
    (asserts! (< current-block (get season-end pool)) ERR-POOL-CLOSED)
    (asserts! (>= contribution (get min-contribution pool)) ERR-INVALID-AMOUNT)
    (asserts! (> (len location) u0) ERR-INVALID-LOCATION)
    
    ;; Check if farmer already in this pool
    (asserts! (is-none (map-get? pool-members { pool-id: pool-id, farmer: farmer })) ERR-ALREADY-EXISTS)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? contribution farmer (as-contract tx-sender)))
    
    ;; Add member to pool
    (map-set pool-members
      { pool-id: pool-id, farmer: farmer }
      {
        contribution: contribution,
        location: location,
        crop-type: crop-type,
        joined-at: current-block,
        total-claims: u0,
        is-active: true
      }
    )
    
    ;; Update pool totals
    (map-set pools
      { pool-id: pool-id }
      (merge pool {
        total-funds: (+ (get total-funds pool) contribution),
        member-count: (+ (get member-count pool) u1)
      })
    )
    
    ;; Update farmer's pool membership list
    (let ((update-result (update-farmer-pools farmer pool-id)))
      (ok true)
    )
  )
)

;; Claims and Payouts
(define-public (submit-claim (pool-id uint) (event-type (string-ascii 20)) (severity uint) (amount-requested uint))
  (let (
    (claim-id (var-get next-claim-id))
    (farmer tx-sender)
    (current-block stacks-block-height)
    (member-info (unwrap! (map-get? pool-members { pool-id: pool-id, farmer: farmer }) ERR-NOT-FOUND))
    (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-NOT-FOUND))
  )
    (asserts! (get is-active member-info) ERR-UNAUTHORIZED)
    (asserts! (get is-active pool) ERR-POOL-CLOSED)
    (asserts! (> severity u0) ERR-INVALID-AMOUNT)
    (asserts! (> amount-requested u0) ERR-INVALID-AMOUNT)
    
    ;; Ensure amount doesn't exceed maximum percentage of contribution
    (let (
      (max-payout (/ (* (get contribution member-info) MAX-PAYOUT-PERCENTAGE) u100))
    )
      (asserts! (<= amount-requested max-payout) ERR-INVALID-AMOUNT)
    )
    
    (map-set weather-claims
      { claim-id: claim-id }
      {
        pool-id: pool-id,
        claimant: farmer,
        event-type: event-type,
        severity: severity,
        location: (get location member-info),
        submitted-at: current-block,
        amount-requested: amount-requested,
        amount-approved: u0,
        status: "pending",
        processed-at: none
      }
    )
    
    (var-set next-claim-id (+ claim-id u1))
    (var-set total-claims (+ (var-get total-claims) u1))
    (ok claim-id)
  )
)

(define-public (process-claim (claim-id uint) (approved-amount uint) (approve bool))
  (let (
    (claim (unwrap! (map-get? weather-claims { claim-id: claim-id }) ERR-NOT-FOUND))
    (pool (unwrap! (map-get? pools { pool-id: (get pool-id claim) }) ERR-NOT-FOUND))
    (current-block stacks-block-height)
    (status (if approve "approved" "rejected"))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (is-eq (get status claim) "pending") ERR-CLAIM-EXISTS)
    (asserts! (<= (- current-block (get submitted-at claim)) CLAIM-WINDOW) ERR-CLAIM-EXPIRED)
    
    (if approve
      (begin
        (asserts! (<= approved-amount (get total-funds pool)) ERR-INSUFFICIENT-FUNDS)
        (asserts! (> approved-amount u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer payout to claimant
        (try! (as-contract (stx-transfer? approved-amount tx-sender (get claimant claim))))
        
        ;; Update pool funds
        (map-set pools
          { pool-id: (get pool-id claim) }
          (merge pool { total-funds: (- (get total-funds pool) approved-amount) })
        )
        
        ;; Update member claim count
        (let (
          (member (unwrap! (map-get? pool-members { pool-id: (get pool-id claim), farmer: (get claimant claim) }) ERR-NOT-FOUND))
        )
          (map-set pool-members
            { pool-id: (get pool-id claim), farmer: (get claimant claim) }
            (merge member { total-claims: (+ (get total-claims member) u1) })
          )
        )
        
        (var-set total-payouts (+ (var-get total-payouts) approved-amount))
      )
      true
    )
    
    ;; Update claim record
    (map-set weather-claims
      { claim-id: claim-id }
      (merge claim {
        amount-approved: approved-amount,
        status: status,
        processed-at: (some current-block)
      })
    )
    
    (ok true)
  )
)

;; Withdrawal and Pool Closure
(define-public (withdraw-from-pool (pool-id uint))
  (let (
    (farmer tx-sender)
    (member (unwrap! (map-get? pool-members { pool-id: pool-id, farmer: farmer }) ERR-NOT-FOUND))
    (pool (unwrap! (map-get? pools { pool-id: pool-id }) ERR-NOT-FOUND))
    (current-block stacks-block-height)
  )
    ;; Can only withdraw if pool season has ended
    (asserts! (>= current-block (get season-end pool)) ERR-POOL-ACTIVE)
    (asserts! (get is-active member) ERR-UNAUTHORIZED)
    
    ;; Calculate remaining contribution (original minus any payouts received)
    (let (
      (contribution (get contribution member))
      (pool-remaining-ratio (if (> (get total-funds pool) u0)
                              (/ (get total-funds pool) 
                                 (+ (get total-funds pool) (var-get total-payouts)))
                              u0))
      (withdrawal-amount (/ (* contribution pool-remaining-ratio) u100))
    )
      (if (> withdrawal-amount u0)
        (begin
          (try! (as-contract (stx-transfer? withdrawal-amount tx-sender farmer)))
          
          ;; Update pool funds
          (map-set pools
            { pool-id: pool-id }
            (merge pool { 
              total-funds: (- (get total-funds pool) withdrawal-amount),
              member-count: (- (get member-count pool) u1)
            })
          )
          
          ;; Deactivate member
          (map-set pool-members
            { pool-id: pool-id, farmer: farmer }
            (merge member { is-active: false })
          )
          
          (ok withdrawal-amount)
        )
        (ok u0)
      )
    )
  )
)

;; Helper Functions
(define-private (update-farmer-pools (farmer principal) (pool-id uint))
  (let (
    (current-pools (default-to { pool-ids: (list) } (map-get? farmer-pool-membership { farmer: farmer })))
    (pool-list (get pool-ids current-pools))
  )
    (match (as-max-len? (append pool-list pool-id) u10)
      some-list (begin
                  (map-set farmer-pool-membership
                    { farmer: farmer }
                    { pool-ids: some-list }
                  )
                  (ok true)
                )
      (ok true)
    )
  )
)

;; Read-only functions
(define-read-only (get-pool-info (pool-id uint))
  (map-get? pools { pool-id: pool-id })
)

(define-read-only (get-member-info (pool-id uint) (farmer principal))
  (map-get? pool-members { pool-id: pool-id, farmer: farmer })
)

(define-read-only (get-claim-info (claim-id uint))
  (map-get? weather-claims { claim-id: claim-id })
)

(define-read-only (get-farmer-pools (farmer principal))
  (map-get? farmer-pool-membership { farmer: farmer })
)

(define-read-only (get-contract-stats)
  {
    total-pools: (var-get total-pools),
    total-claims: (var-get total-claims),
    total-payouts: (var-get total-payouts),
    next-pool-id: (var-get next-pool-id),
    next-claim-id: (var-get next-claim-id)
  }
)

