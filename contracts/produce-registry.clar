;; produce-registry
;; Smart contract to list and verify farm produce for agricultural marketplace

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_PRODUCE_NOT_FOUND (err u301))
(define-constant ERR_PRODUCE_EXISTS (err u302))
(define-constant ERR_INVALID_PRODUCE_DATA (err u303))
(define-constant ERR_INSUFFICIENT_INVENTORY (err u304))
(define-constant ERR_INVALID_CERTIFICATION (err u305))
(define-constant ERR_FARM_NOT_VERIFIED (err u306))
(define-constant ERR_EXPIRED_PRODUCE (err u307))
(define-constant ERR_INVALID_QUALITY_GRADE (err u308))

;; Quality grade constants
(define-constant GRADE_PREMIUM u1)
(define-constant GRADE_STANDARD u2)
(define-constant GRADE_ECONOMY u3)

;; Certification type constants
(define-constant CERT_ORGANIC u1)
(define-constant CERT_NON_GMO u2)
(define-constant CERT_FAIR_TRADE u3)
(define-constant CERT_HEIRLOOM u4)

;; data vars
(define-data-var next-produce-id uint u1)
(define-data-var next-farm-id uint u1)
(define-data-var platform-fee-rate uint u250) ;; 2.5% platform fee
(define-data-var quality-inspector principal tx-sender)

;; data maps
(define-map produce-registry
  { produce-id: uint }
  {
    farmer: principal,
    farm-id: uint,
    name: (string-ascii 100),
    category: (string-ascii 50),
    description: (string-ascii 500),
    quantity: uint,
    unit: (string-ascii 20),
    price-per-unit: uint,
    harvest-date: uint,
    expiry-date: uint,
    quality-grade: uint,
    certifications: (list 10 uint),
    location: (string-ascii 100),
    is-available: bool,
    is-verified: bool,
    created-at: uint,
    updated-at: uint
  }
)

(define-map farm-registry
  { farm-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    location: (string-ascii 100),
    size-acres: uint,
    certification-level: uint,
    contact-info: (string-ascii 200),
    is-verified: bool,
    reputation-score: uint,
    total-sales: uint,
    registered-at: uint
  }
)

(define-map farmer-produce-list
  { farmer: principal }
  { produce-ids: (list 50 uint) }
)

(define-map seasonal-availability
  { produce-id: uint, season: uint }
  { is-available: bool, expected-quantity: uint }
)

(define-map produce-certifications
  { produce-id: uint, certification-type: uint }
  {
    issuer: (string-ascii 100),
    issued-date: uint,
    expiry-date: uint,
    certificate-number: (string-ascii 50),
    is-valid: bool
  }
)

(define-map quality-inspections
  { produce-id: uint }
  {
    inspector: principal,
    inspection-date: uint,
    quality-score: uint,
    notes: (string-ascii 500),
    approved: bool
  }
)

(define-map inventory-updates
  { produce-id: uint, update-id: uint }
  {
    previous-quantity: uint,
    new-quantity: uint,
    reason: (string-ascii 200),
    updated-by: principal,
    timestamp: uint
  }
)

;; public functions

;; Register a new farm
(define-public (register-farm
  (name (string-ascii 100))
  (location (string-ascii 100))
  (size-acres uint)
  (contact-info (string-ascii 200))
)
  (let (
    (farm-id (var-get next-farm-id))
    (caller tx-sender)
  )
    ;; Validate input data
    (asserts! (> (len name) u0) ERR_INVALID_PRODUCE_DATA)
    (asserts! (> (len location) u0) ERR_INVALID_PRODUCE_DATA)
    (asserts! (> size-acres u0) ERR_INVALID_PRODUCE_DATA)
    
    ;; Create farm record
    (map-set farm-registry
      { farm-id: farm-id }
      {
        owner: caller,
        name: name,
        location: location,
        size-acres: size-acres,
        certification-level: u0,
        contact-info: contact-info,
        is-verified: false,
        reputation-score: u50, ;; Start with neutral score
        total-sales: u0,
        registered-at: stacks-block-height
      }
    )
    
    ;; Increment farm ID counter
    (var-set next-farm-id (+ farm-id u1))
    (ok farm-id)
  )
)

;; Register new farm produce
(define-public (register-produce
  (farm-id uint)
  (name (string-ascii 100))
  (category (string-ascii 50))
  (description (string-ascii 500))
  (quantity uint)
  (unit (string-ascii 20))
  (price-per-unit uint)
  (harvest-date uint)
  (expiry-date uint)
  (quality-grade uint)
  (location (string-ascii 100))
)
  (let (
    (produce-id (var-get next-produce-id))
    (caller tx-sender)
    (farm (unwrap! (map-get? farm-registry { farm-id: farm-id }) ERR_FARM_NOT_VERIFIED))
  )
    ;; Only farm owner can register produce
    (asserts! (is-eq caller (get owner farm)) ERR_NOT_AUTHORIZED)
    ;; Validate input data
    (asserts! (> (len name) u0) ERR_INVALID_PRODUCE_DATA)
    (asserts! (> quantity u0) ERR_INVALID_PRODUCE_DATA)
    (asserts! (> price-per-unit u0) ERR_INVALID_PRODUCE_DATA)
    (asserts! (> expiry-date harvest-date) ERR_INVALID_PRODUCE_DATA)
    (asserts! (and (>= quality-grade GRADE_PREMIUM) (<= quality-grade GRADE_ECONOMY)) ERR_INVALID_QUALITY_GRADE)
    
    ;; Create produce record
    (map-set produce-registry
      { produce-id: produce-id }
      {
        farmer: caller,
        farm-id: farm-id,
        name: name,
        category: category,
        description: description,
        quantity: quantity,
        unit: unit,
        price-per-unit: price-per-unit,
        harvest-date: harvest-date,
        expiry-date: expiry-date,
        quality-grade: quality-grade,
        certifications: (list),
        location: location,
        is-available: true,
        is-verified: false,
        created-at: stacks-block-height,
        updated-at: stacks-block-height
      }
    )
    
    ;; Update farmer's produce list
    (update-farmer-produce-list caller produce-id)
    
    ;; Increment produce ID counter
    (var-set next-produce-id (+ produce-id u1))
    (ok produce-id)
  )
)

;; Update produce inventory
(define-public (update-inventory (produce-id uint) (new-quantity uint) (reason (string-ascii 200)))
  (let (
    (produce (unwrap! (map-get? produce-registry { produce-id: produce-id }) ERR_PRODUCE_NOT_FOUND))
    (caller tx-sender)
    (update-counter (get-update-counter produce-id))
  )
    ;; Only farmer can update inventory
    (asserts! (is-eq caller (get farmer produce)) ERR_NOT_AUTHORIZED)
    
    ;; Record inventory update
    (map-set inventory-updates
      { produce-id: produce-id, update-id: update-counter }
      {
        previous-quantity: (get quantity produce),
        new-quantity: new-quantity,
        reason: reason,
        updated-by: caller,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update produce record
    (map-set produce-registry
      { produce-id: produce-id }
      (merge produce {
        quantity: new-quantity,
        is-available: (> new-quantity u0),
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Add quality certification to produce
(define-public (add-certification
  (produce-id uint)
  (certification-type uint)
  (issuer (string-ascii 100))
  (certificate-number (string-ascii 50))
  (expiry-date uint)
)
  (let (
    (produce (unwrap! (map-get? produce-registry { produce-id: produce-id }) ERR_PRODUCE_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only farmer or quality inspector can add certifications
    (asserts! (or (is-eq caller (get farmer produce)) (is-eq caller (var-get quality-inspector))) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= certification-type CERT_ORGANIC) (<= certification-type CERT_HEIRLOOM)) ERR_INVALID_CERTIFICATION)
    
    ;; Add certification record
    (map-set produce-certifications
      { produce-id: produce-id, certification-type: certification-type }
      {
        issuer: issuer,
        issued-date: stacks-block-height,
        expiry-date: expiry-date,
        certificate-number: certificate-number,
        is-valid: true
      }
    )
    
    ;; Update produce certifications list
    (let (
      (current-certs (get certifications produce))
      (updated-certs (unwrap! (as-max-len? (append current-certs certification-type) u10) ERR_INVALID_CERTIFICATION))
    )
      (map-set produce-registry
        { produce-id: produce-id }
        (merge produce {
          certifications: updated-certs,
          updated-at: stacks-block-height
        })
      )
    )
    (ok true)
  )
)

;; Conduct quality inspection
(define-public (inspect-quality
  (produce-id uint)
  (quality-score uint)
  (notes (string-ascii 500))
  (approved bool)
)
  (let (
    (produce (unwrap! (map-get? produce-registry { produce-id: produce-id }) ERR_PRODUCE_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only quality inspector can conduct inspections
    (asserts! (is-eq caller (var-get quality-inspector)) ERR_NOT_AUTHORIZED)
    (asserts! (<= quality-score u100) ERR_INVALID_PRODUCE_DATA)
    
    ;; Record quality inspection
    (map-set quality-inspections
      { produce-id: produce-id }
      {
        inspector: caller,
        inspection-date: stacks-block-height,
        quality-score: quality-score,
        notes: notes,
        approved: approved
      }
    )
    
    ;; Update produce verification status
    (map-set produce-registry
      { produce-id: produce-id }
      (merge produce {
        is-verified: approved,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Set seasonal availability
(define-public (set-seasonal-availability
  (produce-id uint)
  (season uint)
  (available bool)
  (expected-quantity uint)
)
  (let (
    (produce (unwrap! (map-get? produce-registry { produce-id: produce-id }) ERR_PRODUCE_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only farmer can set seasonal availability
    (asserts! (is-eq caller (get farmer produce)) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= season u1) (<= season u4)) ERR_INVALID_PRODUCE_DATA) ;; 1-4 seasons
    
    ;; Set seasonal availability
    (map-set seasonal-availability
      { produce-id: produce-id, season: season }
      { is-available: available, expected-quantity: expected-quantity }
    )
    (ok true)
  )
)

;; Update produce pricing
(define-public (update-pricing (produce-id uint) (new-price uint))
  (let (
    (produce (unwrap! (map-get? produce-registry { produce-id: produce-id }) ERR_PRODUCE_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only farmer can update pricing
    (asserts! (is-eq caller (get farmer produce)) ERR_NOT_AUTHORIZED)
    (asserts! (> new-price u0) ERR_INVALID_PRODUCE_DATA)
    
    ;; Update produce pricing
    (map-set produce-registry
      { produce-id: produce-id }
      (merge produce {
        price-per-unit: new-price,
        updated-at: stacks-block-height
      })
    )
    (ok true)
  )
)

;; read only functions

;; Get produce information
(define-read-only (get-produce-info (produce-id uint))
  (map-get? produce-registry { produce-id: produce-id })
)

;; Get farm information
(define-read-only (get-farm-info (farm-id uint))
  (map-get? farm-registry { farm-id: farm-id })
)

;; Get farmer's produce list
(define-read-only (get-farmer-produce (farmer principal))
  (map-get? farmer-produce-list { farmer: farmer })
)

;; Get seasonal availability
(define-read-only (get-seasonal-availability (produce-id uint) (season uint))
  (map-get? seasonal-availability { produce-id: produce-id, season: season })
)

;; Get produce certification
(define-read-only (get-produce-certification (produce-id uint) (cert-type uint))
  (map-get? produce-certifications { produce-id: produce-id, certification-type: cert-type })
)

;; Get quality inspection
(define-read-only (get-quality-inspection (produce-id uint))
  (map-get? quality-inspections { produce-id: produce-id })
)

;; Check if produce is available
(define-read-only (is-produce-available (produce-id uint))
  (match (map-get? produce-registry { produce-id: produce-id })
    produce (and (get is-available produce) (> (get quantity produce) u0))
    false
  )
)

;; Check if produce is expired
(define-read-only (is-produce-expired (produce-id uint))
  (match (map-get? produce-registry { produce-id: produce-id })
    produce (> stacks-block-height (get expiry-date produce))
    false
  )
)

;; Calculate total value for quantity
(define-read-only (calculate-total-cost (produce-id uint) (quantity uint))
  (match (map-get? produce-registry { produce-id: produce-id })
    produce
    (let (
      (price-per-unit (get price-per-unit produce))
      (base-cost (* price-per-unit quantity))
      (platform-fee (/ (* base-cost (var-get platform-fee-rate)) u10000))
    )
      (ok { base-cost: base-cost, platform-fee: platform-fee, total-cost: (+ base-cost platform-fee) })
    )
    ERR_PRODUCE_NOT_FOUND
  )
)

;; Get next produce ID
(define-read-only (get-next-produce-id)
  (var-get next-produce-id)
)

;; Get next farm ID
(define-read-only (get-next-farm-id)
  (var-get next-farm-id)
)

;; private functions

;; Update farmer's produce list
(define-private (update-farmer-produce-list (farmer principal) (produce-id uint))
  (match (map-get? farmer-produce-list { farmer: farmer })
    existing-record (map-set farmer-produce-list
      { farmer: farmer }
      { produce-ids: (unwrap-panic (as-max-len? (append (get produce-ids existing-record) produce-id) u50)) }
    )
    (map-set farmer-produce-list
      { farmer: farmer }
      { produce-ids: (list produce-id) }
    )
  )
)

;; Get inventory update counter
(define-private (get-update-counter (produce-id uint))
  (let (
    (counter u0)
  )
    ;; Simple counter logic - in practice, this would be more sophisticated
    (+ counter u1)
  )
)
