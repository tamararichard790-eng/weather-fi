;; weather-oracle
;; Oracle contract for WeatherFi - handles weather data reporting and validation
;; Trusted sources can report weather events that trigger insurance payouts

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-UNAUTHORIZED (err u203))
(define-constant ERR-INVALID-DATA (err u204))
(define-constant ERR-EVENT-EXPIRED (err u205))
(define-constant ERR-INSUFFICIENT-CONFIRMATIONS (err u206))
(define-constant ERR-DUPLICATE-REPORT (err u207))
(define-constant ERR-INVALID-SEVERITY (err u208))
(define-constant ERR-INVALID-LOCATION (err u209))

;; Weather severity thresholds
(define-constant MILD-SEVERITY u1)
(define-constant MODERATE-SEVERITY u2)
(define-constant SEVERE-SEVERITY u3)
(define-constant EXTREME-SEVERITY u4)

;; Minimum confirmations needed for event validation
(define-constant MIN-CONFIRMATIONS u2)
;; Event report window in blocks (48 hours)
(define-constant REPORT-WINDOW u288)
;; Maximum age for weather events in blocks (30 days)
(define-constant MAX-EVENT-AGE u4320)

;; Data structures
(define-map weather-events
  { event-id: uint }
  {
    event-type: (string-ascii 20),
    location: (string-ascii 30),
    region: (string-ascii 30),
    severity: uint,
    timestamp: uint,
    reported-at: uint,
    confirmations: uint,
    is-validated: bool,
    trigger-payout: bool,
    reporter: principal
  }
)

(define-map oracle-sources
  { source: principal }
  {
    name: (string-ascii 50),
    is-active: bool,
    reputation-score: uint,
    total-reports: uint,
    correct-reports: uint,
    added-at: uint
  }
)

(define-map event-confirmations
  { event-id: uint, confirmer: principal }
  {
    confirmed-at: uint,
    severity-reported: uint,
    confidence-level: uint
  }
)

(define-map location-weather-history
  { location: (string-ascii 30) }
  { event-ids: (list 20 uint) }
)

(define-map regional-risk-scores
  { region: (string-ascii 30) }
  {
    drought-risk: uint,
    flood-risk: uint,
    storm-risk: uint,
    frost-risk: uint,
    last-updated: uint,
    total-events: uint
  }
)

;; Variables
(define-data-var next-event-id uint u1)
(define-data-var total-events uint u0)
(define-data-var total-validated-events uint u0)
(define-data-var active-oracle-count uint u0)
(define-data-var total-payouts-triggered uint u0)

;; Oracle Management Functions
(define-public (add-oracle-source (source principal) (name (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (is-none (map-get? oracle-sources { source: source })) ERR-ALREADY-EXISTS)
    (asserts! (> (len name) u0) ERR-INVALID-DATA)
    
    (map-set oracle-sources
      { source: source }
      {
        name: name,
        is-active: true,
        reputation-score: u100,
        total-reports: u0,
        correct-reports: u0,
        added-at: stacks-block-height
      }
    )
    
    (var-set active-oracle-count (+ (var-get active-oracle-count) u1))
    (ok true)
  )
)

(define-public (deactivate-oracle-source (source principal))
  (let (
    (oracle (unwrap! (map-get? oracle-sources { source: source }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (get is-active oracle) ERR-NOT-FOUND)
    
    (map-set oracle-sources
      { source: source }
      (merge oracle { is-active: false })
    )
    
    (var-set active-oracle-count (- (var-get active-oracle-count) u1))
    (ok true)
  )
)

;; Weather Event Reporting
(define-public (report-weather-event (event-type (string-ascii 20)) (location (string-ascii 30)) 
                                    (region (string-ascii 30)) (severity uint) (timestamp uint))
  (let (
    (event-id (var-get next-event-id))
    (reporter tx-sender)
    (current-block stacks-block-height)
    (oracle (unwrap! (map-get? oracle-sources { source: reporter }) ERR-UNAUTHORIZED))
  )
    (asserts! (get is-active oracle) ERR-UNAUTHORIZED)
    (asserts! (>= severity MILD-SEVERITY) ERR-INVALID-SEVERITY)
    (asserts! (<= severity EXTREME-SEVERITY) ERR-INVALID-SEVERITY)
    (asserts! (> (len location) u0) ERR-INVALID-LOCATION)
    (asserts! (> (len region) u0) ERR-INVALID-LOCATION)
    (asserts! (> (len event-type) u0) ERR-INVALID-DATA)
    
    ;; Ensure event is not too old
    (asserts! (<= (- current-block timestamp) MAX-EVENT-AGE) ERR-EVENT-EXPIRED)
    
    ;; Determine if this event should trigger payouts
    (let (
      (triggers-payout (>= severity SEVERE-SEVERITY))
    )
      (map-set weather-events
        { event-id: event-id }
        {
          event-type: event-type,
          location: location,
          region: region,
          severity: severity,
          timestamp: timestamp,
          reported-at: current-block,
          confirmations: u1,
          is-validated: false,
          trigger-payout: triggers-payout,
          reporter: reporter
        }
      )
      
      ;; Update oracle statistics
      (map-set oracle-sources
        { source: reporter }
        (merge oracle { total-reports: (+ (get total-reports oracle) u1) })
      )
      
      ;; Update location history and regional risk scores
      (let ((history-update (update-location-history location event-id))
            (risk-update (update-regional-risks region event-type severity)))
        
        (var-set next-event-id (+ event-id u1))
        (var-set total-events (+ (var-get total-events) u1))
        
        (ok event-id)
      )
    )
  )
)

(define-public (confirm-weather-event (event-id uint) (severity uint) (confidence-level uint))
  (let (
    (event (unwrap! (map-get? weather-events { event-id: event-id }) ERR-NOT-FOUND))
    (confirmer tx-sender)
    (current-block stacks-block-height)
    (oracle (unwrap! (map-get? oracle-sources { source: confirmer }) ERR-UNAUTHORIZED))
  )
    (asserts! (get is-active oracle) ERR-UNAUTHORIZED)
    (asserts! (not (is-eq confirmer (get reporter event))) ERR-DUPLICATE-REPORT)
    (asserts! (<= (- current-block (get reported-at event)) REPORT-WINDOW) ERR-EVENT-EXPIRED)
    (asserts! (>= severity MILD-SEVERITY) ERR-INVALID-SEVERITY)
    (asserts! (<= severity EXTREME-SEVERITY) ERR-INVALID-SEVERITY)
    (asserts! (<= confidence-level u100) ERR-INVALID-DATA)
    
    ;; Check if this oracle already confirmed this event
    (asserts! (is-none (map-get? event-confirmations { event-id: event-id, confirmer: confirmer })) ERR-DUPLICATE-REPORT)
    
    ;; Add confirmation
    (map-set event-confirmations
      { event-id: event-id, confirmer: confirmer }
      {
        confirmed-at: current-block,
        severity-reported: severity,
        confidence-level: confidence-level
      }
    )
    
    ;; Update event confirmation count
    (let (
      (new-confirmation-count (+ (get confirmations event) u1))
      (is-now-validated (>= new-confirmation-count MIN-CONFIRMATIONS))
    )
      (map-set weather-events
        { event-id: event-id }
        (merge event {
          confirmations: new-confirmation-count,
          is-validated: is-now-validated
        })
      )
      
      ;; If newly validated and triggers payout, increment counter
      (if (and is-now-validated (get trigger-payout event) (not (get is-validated event)))
        (begin
          (var-set total-validated-events (+ (var-get total-validated-events) u1))
          (var-set total-payouts-triggered (+ (var-get total-payouts-triggered) u1))
        )
        (if is-now-validated
          (var-set total-validated-events (+ (var-get total-validated-events) u1))
          true
        )
      )
      
      ;; Update oracle statistics
      (map-set oracle-sources
        { source: confirmer }
        (merge oracle { total-reports: (+ (get total-reports oracle) u1) })
      )
      
      (ok is-now-validated)
    )
  )
)

;; Event Validation and Queries
(define-public (validate-event-for-payout (event-id uint))
  (let (
    (event (unwrap! (map-get? weather-events { event-id: event-id }) ERR-NOT-FOUND))
  )
    (ok {
      is-validated: (get is-validated event),
      triggers-payout: (get trigger-payout event),
      confirmations: (get confirmations event),
      severity: (get severity event),
      location: (get location event)
    })
  )
)

;; Helper Functions
(define-private (update-location-history (location (string-ascii 30)) (event-id uint))
  (let (
    (current-history (default-to { event-ids: (list) } (map-get? location-weather-history { location: location })))
    (event-list (get event-ids current-history))
  )
    (match (as-max-len? (append event-list event-id) u20)
      some-list (begin
                  (map-set location-weather-history
                    { location: location }
                    { event-ids: some-list }
                  )
                  (ok true)
                )
      (ok true)
    )
  )
)

(define-private (update-regional-risks (region (string-ascii 30)) (event-type (string-ascii 20)) (severity uint))
  (let (
    (current-risks (default-to {
      drought-risk: u0,
      flood-risk: u0,
      storm-risk: u0,
      frost-risk: u0,
      last-updated: u0,
      total-events: u0
    } (map-get? regional-risk-scores { region: region })))
    (risk-increase (if (>= severity SEVERE-SEVERITY) u10 u5))
  )
    (map-set regional-risk-scores
      { region: region }
      (merge current-risks {
        drought-risk: (if (is-eq event-type "drought") 
                        (+ (get drought-risk current-risks) risk-increase)
                        (get drought-risk current-risks)),
        flood-risk: (if (is-eq event-type "flood")
                      (+ (get flood-risk current-risks) risk-increase)
                      (get flood-risk current-risks)),
        storm-risk: (if (is-eq event-type "storm")
                      (+ (get storm-risk current-risks) risk-increase)
                      (get storm-risk current-risks)),
        frost-risk: (if (is-eq event-type "frost")
                      (+ (get frost-risk current-risks) risk-increase)
                      (get frost-risk current-risks)),
        last-updated: stacks-block-height,
        total-events: (+ (get total-events current-risks) u1)
      })
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-weather-event (event-id uint))
  (map-get? weather-events { event-id: event-id })
)

(define-read-only (get-oracle-info (source principal))
  (map-get? oracle-sources { source: source })
)

(define-read-only (get-event-confirmations (event-id uint) (confirmer principal))
  (map-get? event-confirmations { event-id: event-id, confirmer: confirmer })
)

(define-read-only (get-location-history (location (string-ascii 30)))
  (map-get? location-weather-history { location: location })
)

(define-read-only (get-regional-risks (region (string-ascii 30)))
  (map-get? regional-risk-scores { region: region })
)

(define-read-only (check-payout-eligibility (location (string-ascii 30)) (event-type (string-ascii 20)) (min-severity uint))
  (let (
    (history (default-to { event-ids: (list) } (map-get? location-weather-history { location: location })))
    (recent-events (get event-ids history))
  )
    (ok {
      location: location,
      recent-event-count: (len recent-events),
      eligible-for-payout: (check-recent-severe-events recent-events event-type min-severity)
    })
  )
)

(define-read-only (get-oracle-stats)
  {
    total-events: (var-get total-events),
    total-validated-events: (var-get total-validated-events),
    active-oracles: (var-get active-oracle-count),
    payouts-triggered: (var-get total-payouts-triggered),
    next-event-id: (var-get next-event-id)
  }
)

;; Helper read-only function to check for recent severe events
(define-private (check-recent-severe-events (event-ids (list 20 uint)) (event-type (string-ascii 20)) (min-severity uint))
  (> (len (filter check-event-severity event-ids)) u0)
)

(define-private (check-event-severity (event-id uint))
  (let (
    (event (map-get? weather-events { event-id: event-id }))
  )
    (match event
      some-event (and 
                   (get is-validated some-event)
                   (>= (get severity some-event) SEVERE-SEVERITY)
                   (<= (- stacks-block-height (get timestamp some-event)) MAX-EVENT-AGE))
      false
    )
  )
)

