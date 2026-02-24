;; NutrientProof
;; Tokenizes fertilizer composition data with oracle-fed on-chain verification
;; of application compliance and environmental impact.

;; -------------------------------------------------------------------
;; Constants
;; -------------------------------------------------------------------

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-OWNER             (err u100))
(define-constant ERR-NOT-AUTHORIZED        (err u101))
(define-constant ERR-TOKEN-NOT-FOUND       (err u102))
(define-constant ERR-ALREADY-EXISTS        (err u103))
(define-constant ERR-INVALID-PARAM         (err u104))
(define-constant ERR-ORACLE-NOT-REGISTERED (err u105))
(define-constant ERR-COMPLIANCE-FAILED     (err u106))
(define-constant ERR-TRANSFER-FAILED       (err u107))
(define-constant ERR-NOT-TOKEN-OWNER       (err u108))
(define-constant ERR-REPORT-NOT-FOUND      (err u109))
(define-constant ERR-BATCH-NOT-FOUND       (err u110))
(define-constant ERR-ALREADY-VERIFIED      (err u111))
(define-constant ERR-EXPIRED               (err u112))

;; Compliance thresholds (values are integers scaled by 100 for 2 decimal places)
;; MAX-NITRATE-PPM    : 50.00 ppm  -> u5000
;; MAX-PHOSPHORUS-PPM : 25.00 ppm  -> u2500
;; MAX-HEAVY-METAL-PPM:  1.00 ppm  -> u100
;; MIN-ORGANIC-RATIO  : 20.00%     -> u2000
(define-constant MAX-NITRATE-PPM        u5000)
(define-constant MAX-PHOSPHORUS-PPM     u2500)
(define-constant MAX-HEAVY-METAL-PPM    u100)
(define-constant MIN-ORGANIC-RATIO      u2000)
(define-constant REPORT-VALIDITY-BLOCKS u1440)  ;; ~10 days at 10 min/block

;; -------------------------------------------------------------------
;; NFT definition (SIP-009)
;; -------------------------------------------------------------------

(define-non-fungible-token nutrient-proof-token uint)

;; -------------------------------------------------------------------
;; Data vars
;; -------------------------------------------------------------------

(define-data-var last-token-id   uint u0)
(define-data-var last-batch-id   uint u0)
(define-data-var last-report-id  uint u0)
(define-data-var protocol-paused bool false)

;; -------------------------------------------------------------------
;; Oracle registry
;; -------------------------------------------------------------------

(define-map registered-oracles
  { oracle: principal }
  {
    name:              (string-ascii 64),
    active:            bool,
    reports-submitted: uint,
    registered-at:     uint
  }
)

;; -------------------------------------------------------------------
;; Fertilizer batch data
;; -------------------------------------------------------------------

(define-map fertilizer-batches
  { batch-id: uint }
  {
    producer:         principal,
    product-name:     (string-ascii 128),
    lot-number:       (string-ascii 32),
    ;; Nutrient composition (percentage * 100)
    nitrogen-pct:     uint,
    phosphorus-pct:   uint,
    potassium-pct:    uint,
    sulfur-pct:       uint,
    calcium-pct:      uint,
    magnesium-pct:    uint,
    ;; Contaminant levels (ppm * 100)
    nitrate-ppm:      uint,
    lead-ppm:         uint,
    cadmium-ppm:      uint,
    arsenic-ppm:      uint,
    ;; Organic content ratio (percentage * 100)
    organic-ratio:    uint,
    ;; Metadata
    production-block: uint,
    expiry-block:     uint,
    ipfs-cid:         (string-ascii 64),
    verified:         bool,
    compliance-score: uint   ;; 0-10000 basis points
  }
)

;; -------------------------------------------------------------------
;; NFT token <-> batch bidirectional mapping
;; -------------------------------------------------------------------

(define-map token-to-batch
  { token-id: uint }
  { batch-id: uint }
)

(define-map batch-to-token
  { batch-id: uint }
  { token-id: uint }
)

;; -------------------------------------------------------------------
;; Oracle compliance reports
;; -------------------------------------------------------------------

(define-map compliance-reports
  { report-id: uint }
  {
    oracle:              principal,
    batch-id:            uint,
    field-id:            (string-ascii 32),
    application-rate:    uint,   ;; kg/ha * 100
    application-block:   uint,
    nitrate-runoff:      uint,   ;; ppm * 100
    phosphorus-runoff:   uint,   ;; ppm * 100
    soil-ph:             uint,   ;; pH * 100 (e.g. 650 = 6.50)
    environmental-score: uint,   ;; 0-10000
    compliant:           bool,
    notes:               (string-ascii 256)
  }
)

;; -------------------------------------------------------------------
;; Batch -> reports index
;; -------------------------------------------------------------------

(define-map batch-report-count
  { batch-id: uint }
  { count: uint }
)

(define-map batch-reports
  { batch-id: uint, index: uint }
  { report-id: uint }
)

;; -------------------------------------------------------------------
;; Application records
;; -------------------------------------------------------------------

(define-map application-records
  { batch-id: uint, field-id: (string-ascii 32) }
  {
    applicator:        principal,
    application-block: uint,
    rate-kg-ha:        uint,
    area-ha:           uint,
    report-id:         (optional uint),
    status:            (string-ascii 16)  ;; "pending" | "verified" | "flagged"
  }
)

;; -------------------------------------------------------------------
;; Environmental impact ledger per field
;; -------------------------------------------------------------------

(define-map field-impact-ledger
  { field-id: (string-ascii 32) }
  {
    total-nitrogen-applied:   uint,
    total-phosphorus-applied: uint,
    average-runoff-score:     uint,
    application-count:        uint,
    last-updated-block:       uint
  }
)

;; -------------------------------------------------------------------
;; Token URI storage
;; -------------------------------------------------------------------

(define-map token-uri
  { token-id: uint }
  { uri: (string-ascii 256) }
)

;; -------------------------------------------------------------------
;; Read-only helpers
;; -------------------------------------------------------------------

(define-read-only (get-last-token-id)
  (ok (var-get last-token-id))
)

(define-read-only (get-token-owner (token-id uint))
  (ok (nft-get-owner? nutrient-proof-token token-id))
)

(define-read-only (get-token-uri (token-id uint))
  (ok (map-get? token-uri { token-id: token-id }))
)

(define-read-only (get-batch (batch-id uint))
  (map-get? fertilizer-batches { batch-id: batch-id })
)

(define-read-only (get-token-batch (token-id uint))
  (map-get? token-to-batch { token-id: token-id })
)

(define-read-only (get-batch-token (batch-id uint))
  (map-get? batch-to-token { batch-id: batch-id })
)

(define-read-only (get-report (report-id uint))
  (map-get? compliance-reports { report-id: report-id })
)

(define-read-only (get-oracle (oracle principal))
  (map-get? registered-oracles { oracle: oracle })
)

(define-read-only (is-oracle-active (oracle principal))
  (match (map-get? registered-oracles { oracle: oracle })
    entry (get active entry)
    false
  )
)

(define-read-only (get-batch-report-count (batch-id uint))
  (match (map-get? batch-report-count { batch-id: batch-id })
    entry (get count entry)
    u0
  )
)

(define-read-only (get-batch-report-at (batch-id uint) (index uint))
  (map-get? batch-reports { batch-id: batch-id, index: index })
)

(define-read-only (get-application-record (batch-id uint) (field-id (string-ascii 32)))
  (map-get? application-records { batch-id: batch-id, field-id: field-id })
)

(define-read-only (get-field-impact (field-id (string-ascii 32)))
  (map-get? field-impact-ledger { field-id: field-id })
)

(define-read-only (is-paused)
  (var-get protocol-paused)
)

;; -------------------------------------------------------------------
;; Private: compute compliance score (0-10000 basis points)
;; Five sub-scores each capped at their respective max share.
;; -------------------------------------------------------------------

(define-private (compute-compliance-score
    (nitrate-ppm   uint)
    (lead-ppm      uint)
    (cadmium-ppm   uint)
    (arsenic-ppm   uint)
    (organic-ratio uint))
  (let (
    (nitrate-score
      (if (<= nitrate-ppm MAX-NITRATE-PPM)
        (- u2000 (/ (* nitrate-ppm u2000) MAX-NITRATE-PPM))
        u0))
    (lead-score
      (if (<= lead-ppm MAX-HEAVY-METAL-PPM)
        (- u2000 (/ (* lead-ppm u2000) MAX-HEAVY-METAL-PPM))
        u0))
    (cadmium-score
      (if (<= cadmium-ppm MAX-HEAVY-METAL-PPM)
        (- u1000 (/ (* cadmium-ppm u1000) MAX-HEAVY-METAL-PPM))
        u0))
    (arsenic-score
      (if (<= arsenic-ppm MAX-HEAVY-METAL-PPM)
        (- u1000 (/ (* arsenic-ppm u1000) MAX-HEAVY-METAL-PPM))
        u0))
    (organic-score
      (if (>= organic-ratio MIN-ORGANIC-RATIO)
        (if (>= organic-ratio u10000) u4000 (/ (* organic-ratio u4000) u10000))
        u0))
  )
    (+ nitrate-score (+ lead-score (+ cadmium-score (+ arsenic-score organic-score))))
  )
)

;; -------------------------------------------------------------------
;; Private: check all hard-limit thresholds for a batch
;; -------------------------------------------------------------------

(define-private (is-batch-compliant (batch-id uint))
  (match (map-get? fertilizer-batches { batch-id: batch-id })
    batch
      (and
        (<= (get nitrate-ppm batch)   MAX-NITRATE-PPM)
        (<= (get lead-ppm batch)      MAX-HEAVY-METAL-PPM)
        (<= (get cadmium-ppm batch)   MAX-HEAVY-METAL-PPM)
        (<= (get arsenic-ppm batch)   MAX-HEAVY-METAL-PPM)
        (>= (get organic-ratio batch) MIN-ORGANIC-RATIO)
      )
    false
  )
)

;; -------------------------------------------------------------------
;; Private: update per-field environmental impact ledger
;; -------------------------------------------------------------------

(define-private (update-field-impact
    (field-id          (string-ascii 32))
    (batch-id          uint)
    (nitrate-runoff    uint)
    (phosphorus-runoff uint)
    (env-score         uint))
  (let (
    (batch (unwrap-panic (map-get? fertilizer-batches { batch-id: batch-id })))
    (existing (default-to
      {
        total-nitrogen-applied:   u0,
        total-phosphorus-applied: u0,
        average-runoff-score:     u0,
        application-count:        u0,
        last-updated-block:       u0
      }
      (map-get? field-impact-ledger { field-id: field-id })
    ))
    (new-count (+ (get application-count existing) u1))
    (new-avg   (/ (+ (* (get average-runoff-score existing)
                        (get application-count existing))
                     env-score)
                  new-count))
  )
    (map-set field-impact-ledger
      { field-id: field-id }
      {
        total-nitrogen-applied:
          (+ (get total-nitrogen-applied existing) (get nitrogen-pct batch)),
        total-phosphorus-applied:
          (+ (get total-phosphorus-applied existing) (get phosphorus-pct batch)),
        average-runoff-score: new-avg,
        application-count:    new-count,
        last-updated-block:   stacks-block-height
      }
    )
  )
)

;; -------------------------------------------------------------------
;; Admin: pause / unpause the protocol
;; -------------------------------------------------------------------

(define-public (set-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (ok (var-set protocol-paused paused))
  )
)

;; -------------------------------------------------------------------
;; Admin: oracle management
;; -------------------------------------------------------------------

(define-public (register-oracle (oracle principal) (name (string-ascii 64)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (is-none (map-get? registered-oracles { oracle: oracle })) ERR-ALREADY-EXISTS)
    (ok (map-set registered-oracles
      { oracle: oracle }
      {
        name:              name,
        active:            true,
        reports-submitted: u0,
        registered-at:     stacks-block-height
      }
    ))
  )
)

(define-public (deactivate-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (match (map-get? registered-oracles { oracle: oracle })
      entry
        (ok (map-set registered-oracles
          { oracle: oracle }
          (merge entry { active: false })
        ))
      ERR-ORACLE-NOT-REGISTERED
    )
  )
)

(define-public (reactivate-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (match (map-get? registered-oracles { oracle: oracle })
      entry
        (ok (map-set registered-oracles
          { oracle: oracle }
          (merge entry { active: true })
        ))
      ERR-ORACLE-NOT-REGISTERED
    )
  )
)

;; -------------------------------------------------------------------
;; Producer: register a new fertilizer batch
;; -------------------------------------------------------------------

(define-public (register-batch
    (product-name   (string-ascii 128))
    (lot-number     (string-ascii 32))
    (nitrogen-pct   uint)
    (phosphorus-pct uint)
    (potassium-pct  uint)
    (sulfur-pct     uint)
    (calcium-pct    uint)
    (magnesium-pct  uint)
    (nitrate-ppm    uint)
    (lead-ppm       uint)
    (cadmium-ppm    uint)
    (arsenic-ppm    uint)
    (organic-ratio  uint)
    (expiry-blocks  uint)
    (ipfs-cid       (string-ascii 64)))
  (let (
    (new-batch-id (+ (var-get last-batch-id) u1))
    (score        (compute-compliance-score
                    nitrate-ppm lead-ppm cadmium-ppm arsenic-ppm organic-ratio))
    (expiry-block (+ stacks-block-height expiry-blocks))
  )
    (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> expiry-blocks u0)           ERR-INVALID-PARAM)
    (asserts! (<= nitrogen-pct   u10000)     ERR-INVALID-PARAM)
    (asserts! (<= phosphorus-pct u10000)     ERR-INVALID-PARAM)
    (asserts! (<= potassium-pct  u10000)     ERR-INVALID-PARAM)
    (map-set fertilizer-batches
      { batch-id: new-batch-id }
      {
        producer:         tx-sender,
        product-name:     product-name,
        lot-number:       lot-number,
        nitrogen-pct:     nitrogen-pct,
        phosphorus-pct:   phosphorus-pct,
        potassium-pct:    potassium-pct,
        sulfur-pct:       sulfur-pct,
        calcium-pct:      calcium-pct,
        magnesium-pct:    magnesium-pct,
        nitrate-ppm:      nitrate-ppm,
        lead-ppm:         lead-ppm,
        cadmium-ppm:      cadmium-ppm,
        arsenic-ppm:      arsenic-ppm,
        organic-ratio:    organic-ratio,
        production-block: stacks-block-height,
        expiry-block:     expiry-block,
        ipfs-cid:         ipfs-cid,
        verified:         false,
        compliance-score: score
      }
    )
    (var-set last-batch-id new-batch-id)
    (ok new-batch-id)
  )
)

;; -------------------------------------------------------------------
;; Producer: mint an NFT for a compliant, non-expired batch
;; -------------------------------------------------------------------

(define-public (mint-token (batch-id uint) (token-uri-str (string-ascii 256)))
  (let (
    (new-token-id (+ (var-get last-token-id) u1))
    (batch (unwrap! (map-get? fertilizer-batches { batch-id: batch-id }) ERR-BATCH-NOT-FOUND))
  )
    (asserts! (not (var-get protocol-paused))              ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get producer batch) tx-sender)       ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? batch-to-token { batch-id: batch-id })) ERR-ALREADY-EXISTS)
    (asserts! (is-batch-compliant batch-id)                ERR-COMPLIANCE-FAILED)
    (asserts! (< stacks-block-height (get expiry-block batch)) ERR-EXPIRED)
    (try! (nft-mint? nutrient-proof-token new-token-id tx-sender))
    (map-set token-to-batch { token-id: new-token-id } { batch-id: batch-id })
    (map-set batch-to-token { batch-id: batch-id }     { token-id: new-token-id })
    (map-set token-uri      { token-id: new-token-id } { uri: token-uri-str })
    (map-set fertilizer-batches { batch-id: batch-id }
      (merge batch { verified: true })
    )
    (var-set last-token-id new-token-id)
    (ok new-token-id)
  )
)

;; -------------------------------------------------------------------
;; SIP-009 transfer
;; -------------------------------------------------------------------

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender sender) ERR-NOT-TOKEN-OWNER)
    (asserts!
      (is-eq (some sender) (nft-get-owner? nutrient-proof-token token-id))
      ERR-NOT-TOKEN-OWNER
    )
    (try! (nft-transfer? nutrient-proof-token token-id sender recipient))
    (ok true)
  )
)

;; -------------------------------------------------------------------
;; Applicator: log a fertilizer application event
;; -------------------------------------------------------------------

(define-public (log-application
    (batch-id   uint)
    (field-id   (string-ascii 32))
    (rate-kg-ha uint)
    (area-ha    uint))
  (let (
    (batch (unwrap! (map-get? fertilizer-batches { batch-id: batch-id }) ERR-BATCH-NOT-FOUND))
  )
    (asserts! (not (var-get protocol-paused))                  ERR-NOT-AUTHORIZED)
    (asserts! (get verified batch)                             ERR-COMPLIANCE-FAILED)
    (asserts! (< stacks-block-height (get expiry-block batch)) ERR-EXPIRED)
    (asserts! (> rate-kg-ha u0)                                ERR-INVALID-PARAM)
    (asserts! (> area-ha u0)                                   ERR-INVALID-PARAM)
    (map-set application-records
      { batch-id: batch-id, field-id: field-id }
      {
        applicator:        tx-sender,
        application-block: stacks-block-height,
        rate-kg-ha:        rate-kg-ha,
        area-ha:           area-ha,
        report-id:         none,
        status:            "pending"
      }
    )
    (ok true)
  )
)

;; -------------------------------------------------------------------
;; Oracle: submit an environmental compliance report
;; -------------------------------------------------------------------

(define-public (submit-compliance-report
    (batch-id            uint)
    (field-id            (string-ascii 32))
    (application-rate    uint)
    (nitrate-runoff      uint)
    (phosphorus-runoff   uint)
    (soil-ph             uint)
    (environmental-score uint)
    (compliant           bool)
    (notes               (string-ascii 256)))
  (let (
    (new-report-id  (+ (var-get last-report-id) u1))
    (oracle-entry   (unwrap! (map-get? registered-oracles { oracle: tx-sender })
                      ERR-ORACLE-NOT-REGISTERED))
    (batch          (unwrap! (map-get? fertilizer-batches { batch-id: batch-id })
                      ERR-BATCH-NOT-FOUND))
    (current-count  (get-batch-report-count batch-id))
  )
    (asserts! (not (var-get protocol-paused))      ERR-NOT-AUTHORIZED)
    (asserts! (get active oracle-entry)            ERR-ORACLE-NOT-REGISTERED)
    (asserts! (<= environmental-score u10000)      ERR-INVALID-PARAM)
    ;; soil-ph must be between 3.00 and 11.00 (u300 to u1100)
    (asserts! (and (>= soil-ph u300) (<= soil-ph u1100)) ERR-INVALID-PARAM)

    ;; Persist the report
    (map-set compliance-reports
      { report-id: new-report-id }
      {
        oracle:              tx-sender,
        batch-id:            batch-id,
        field-id:            field-id,
        application-rate:    application-rate,
        application-block:   stacks-block-height,
        nitrate-runoff:      nitrate-runoff,
        phosphorus-runoff:   phosphorus-runoff,
        soil-ph:             soil-ph,
        environmental-score: environmental-score,
        compliant:           compliant,
        notes:               notes
      }
    )

    ;; Index the report under its batch
    (map-set batch-reports
      { batch-id: batch-id, index: current-count }
      { report-id: new-report-id }
    )
    (map-set batch-report-count
      { batch-id: batch-id }
      { count: (+ current-count u1) }
    )

    ;; Update application record status if one exists
    (match (map-get? application-records { batch-id: batch-id, field-id: field-id })
      app-rec
        (map-set application-records
          { batch-id: batch-id, field-id: field-id }
          (merge app-rec {
            report-id: (some new-report-id),
            status:    (if compliant "verified" "flagged")
          })
        )
      true
    )

    ;; Increment oracle report counter
    (map-set registered-oracles
      { oracle: tx-sender }
      (merge oracle-entry {
        reports-submitted: (+ (get reports-submitted oracle-entry) u1)
      })
    )

    ;; Update the field-level impact ledger
    (update-field-impact
      field-id batch-id nitrate-runoff phosphorus-runoff environmental-score)

    (var-set last-report-id new-report-id)
    (ok new-report-id)
  )
)

;; -------------------------------------------------------------------
;; Owner/producer: challenge a report and flag the application
;; -------------------------------------------------------------------

(define-public (challenge-report (report-id uint) (reason (string-ascii 256)))
  (let (
    (report (unwrap! (map-get? compliance-reports { report-id: report-id })
               ERR-REPORT-NOT-FOUND))
    (batch  (unwrap! (map-get? fertilizer-batches { batch-id: (get batch-id report) })
               ERR-BATCH-NOT-FOUND))
  )
    (asserts!
      (or (is-eq tx-sender CONTRACT-OWNER)
          (is-eq tx-sender (get producer batch)))
      ERR-NOT-AUTHORIZED
    )
    (match (map-get? application-records
              { batch-id: (get batch-id report), field-id: (get field-id report) })
      app-rec
        (map-set application-records
          { batch-id: (get batch-id report), field-id: (get field-id report) }
          (merge app-rec { status: "flagged" })
        )
      true
    )
    (ok true)
  )
)

;; -------------------------------------------------------------------
;; Token owner: update token URI
;; -------------------------------------------------------------------

(define-public (update-token-uri (token-id uint) (new-uri (string-ascii 256)))
  (begin
    (asserts!
      (is-eq (some tx-sender) (nft-get-owner? nutrient-proof-token token-id))
      ERR-NOT-TOKEN-OWNER
    )
    (map-set token-uri { token-id: token-id } { uri: new-uri })
    (ok true)
  )
)

;; -------------------------------------------------------------------
;; Token owner: burn token
;; -------------------------------------------------------------------

(define-public (burn-token (token-id uint))
  (begin
    (asserts!
      (is-eq (some tx-sender) (nft-get-owner? nutrient-proof-token token-id))
      ERR-NOT-TOKEN-OWNER
    )
    (try! (nft-burn? nutrient-proof-token token-id tx-sender))
    (ok true)
  )
)

;; -------------------------------------------------------------------
;; Read-only: full batch summary
;; -------------------------------------------------------------------

(define-read-only (get-batch-summary (batch-id uint))
  (match (map-get? fertilizer-batches { batch-id: batch-id })
    batch
      (ok {
        batch:        batch,
        token:        (map-get? batch-to-token { batch-id: batch-id }),
        report-count: (get-batch-report-count batch-id),
        is-compliant: (is-batch-compliant batch-id),
        is-expired:   (>= stacks-block-height (get expiry-block batch))
      })
    ERR-BATCH-NOT-FOUND
  )
)

;; -------------------------------------------------------------------
;; Read-only: validate a batch against caller-supplied thresholds
;; Useful for external integrators with different regulatory limits.
;; -------------------------------------------------------------------

(define-read-only (validate-batch-custom
    (batch-id        uint)
    (max-nitrate     uint)
    (max-heavy-metal uint)
    (min-organic     uint))
  (match (map-get? fertilizer-batches { batch-id: batch-id })
    batch
      (ok {
        passes-nitrate:   (<= (get nitrate-ppm batch)   max-nitrate),
        passes-lead:      (<= (get lead-ppm batch)      max-heavy-metal),
        passes-cadmium:   (<= (get cadmium-ppm batch)   max-heavy-metal),
        passes-arsenic:   (<= (get arsenic-ppm batch)   max-heavy-metal),
        passes-organic:   (>= (get organic-ratio batch) min-organic),
        compliance-score: (get compliance-score batch)
      })
    ERR-BATCH-NOT-FOUND
  )
)
