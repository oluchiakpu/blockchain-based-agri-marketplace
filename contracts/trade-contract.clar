;; trade-contract
;; Smart contract for direct farmer-to-consumer sales and settlements

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u400))
(define-constant ERR_ORDER_NOT_FOUND (err u401))
(define-constant ERR_ORDER_EXISTS (err u402))
(define-constant ERR_INVALID_ORDER_DATA (err u403))
(define-constant ERR_ORDER_ALREADY_ACCEPTED (err u404))
(define-constant ERR_ORDER_NOT_ACCEPTED (err u405))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u406))
(define-constant ERR_ORDER_EXPIRED (err u407))
(define-constant ERR_DELIVERY_NOT_CONFIRMED (err u408))
(define-constant ERR_DISPUTE_EXISTS (err u409))
(define-constant ERR_RATING_ALREADY_GIVEN (err u410))

;; Order status constants
(define-constant ORDER_STATUS_PENDING u1)
(define-constant ORDER_STATUS_ACCEPTED u2)
(define-constant ORDER_STATUS_IN_TRANSIT u3)
(define-constant ORDER_STATUS_DELIVERED u4)
(define-constant ORDER_STATUS_COMPLETED u5)
(define-constant ORDER_STATUS_DISPUTED u6)
(define-constant ORDER_STATUS_CANCELLED u7)

;; Quality rating constants
(define-constant RATING_EXCELLENT u5)
(define-constant RATING_GOOD u4)
(define-constant RATING_AVERAGE u3)
(define-constant RATING_POOR u2)
(define-constant RATING_TERRIBLE u1)

;; data vars
(define-data-var next-order-id uint u1)
(define-data-var platform-fee-rate uint u250) ;; 2.5% platform fee
(define-data-var escrow-timeout-blocks uint u1008) ;; ~1 week timeout
(define-data-var dispute-resolution-period uint u144) ;; ~24 hours

;; data maps
(define-map orders
  { order-id: uint }
  {
    buyer: principal,
    farmer: principal,
    produce-id: uint,
    quantity: uint,
    price-per-unit: uint,
    total-amount: uint,
    platform-fee: uint,
    delivery-address: (string-ascii 200),
    delivery-date: uint,
    status: uint,
    created-at: uint,
    accepted-at: (optional uint),
    shipped-at: (optional uint),
    delivered-at: (optional uint),
    completed-at: (optional uint)
  }
)

(define-map order-payments
  { order-id: uint }
  {
    amount-escrowed: uint,
    platform-fee-paid: uint,
    farmer-payout: uint,
    buyer-refund: uint,
    payment-released: bool
  }
)

(define-map order-disputes
  { order-id: uint }
  {
    disputed-by: principal,
    dispute-reason: (string-ascii 500),
    evidence: (string-ascii 1000),
    created-at: uint,
    resolved: bool,
    resolution: (optional (string-ascii 500))
  }
)

(define-map delivery-confirmations
  { order-id: uint }
  {
    confirmed-by: principal,
    confirmation-date: uint,
    delivery-notes: (string-ascii 500),
    quality-rating: uint,
    photos-hash: (optional (string-ascii 64))
  }
)

(define-map transaction-ratings
  { order-id: uint, rater: principal }
  {
    rating: uint,
    review: (string-ascii 500),
    rating-date: uint
  }
)

(define-map user-trade-history
  { user: principal }
  { order-ids: (list 100 uint) }
)

(define-map escrow-balances
  { order-id: uint }
  { balance: uint, locked-until: uint }
)

(define-map quality-guarantees
  { order-id: uint }
  {
    guaranteed-grade: uint,
    freshness-guarantee: uint,
    organic-certified: bool,
    money-back-guarantee: bool
  }
)

;; public functions

;; Create a purchase order
(define-public (create-order
  (produce-id uint)
  (farmer principal)
  (quantity uint)
  (price-per-unit uint)
  (delivery-address (string-ascii 200))
  (delivery-date uint)
)
  (let (
    (order-id (var-get next-order-id))
    (caller tx-sender)
    (total-amount (* quantity price-per-unit))
    (platform-fee (/ (* total-amount (var-get platform-fee-rate)) u10000))
    (total-payment (+ total-amount platform-fee))
  )
    ;; Validate input data
    (asserts! (> quantity u0) ERR_INVALID_ORDER_DATA)
    (asserts! (> price-per-unit u0) ERR_INVALID_ORDER_DATA)
    (asserts! (> delivery-date stacks-block-height) ERR_INVALID_ORDER_DATA)
    (asserts! (not (is-eq caller farmer)) ERR_NOT_AUTHORIZED)
    
    ;; Transfer payment to escrow
    (try! (stx-transfer? total-payment caller (as-contract tx-sender)))
    
    ;; Create order record
    (map-set orders
      { order-id: order-id }
      {
        buyer: caller,
        farmer: farmer,
        produce-id: produce-id,
        quantity: quantity,
        price-per-unit: price-per-unit,
        total-amount: total-amount,
        platform-fee: platform-fee,
        delivery-address: delivery-address,
        delivery-date: delivery-date,
        status: ORDER_STATUS_PENDING,
        created-at: stacks-block-height,
        accepted-at: none,
        shipped-at: none,
        delivered-at: none,
        completed-at: none
      }
    )
    
    ;; Initialize payment record
    (map-set order-payments
      { order-id: order-id }
      {
        amount-escrowed: total-amount,
        platform-fee-paid: platform-fee,
        farmer-payout: u0,
        buyer-refund: u0,
        payment-released: false
      }
    )
    
    ;; Set escrow balance with timeout
    (map-set escrow-balances
      { order-id: order-id }
      {
        balance: total-payment,
        locked-until: (+ stacks-block-height (var-get escrow-timeout-blocks))
      }
    )
    
    ;; Update trade history
    (update-trade-history caller order-id)
    (update-trade-history farmer order-id)
    
    ;; Increment order ID
    (var-set next-order-id (+ order-id u1))
    (ok order-id)
  )
)

;; Farmer accepts order
(define-public (accept-order (order-id uint) (estimated-ship-date uint))
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only farmer can accept order
    (asserts! (is-eq caller (get farmer order)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order) ORDER_STATUS_PENDING) ERR_ORDER_ALREADY_ACCEPTED)
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order {
        status: ORDER_STATUS_ACCEPTED,
        accepted-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Mark order as shipped
(define-public (ship-order
  (order-id uint)
  (tracking-info (string-ascii 100))
  (estimated-delivery uint)
)
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only farmer can ship order
    (asserts! (is-eq caller (get farmer order)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order) ORDER_STATUS_ACCEPTED) ERR_ORDER_NOT_ACCEPTED)
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order {
        status: ORDER_STATUS_IN_TRANSIT,
        shipped-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Confirm delivery
(define-public (confirm-delivery
  (order-id uint)
  (quality-rating uint)
  (delivery-notes (string-ascii 500))
)
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only buyer can confirm delivery
    (asserts! (is-eq caller (get buyer order)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order) ORDER_STATUS_IN_TRANSIT) ERR_ORDER_NOT_ACCEPTED)
    (asserts! (and (>= quality-rating RATING_TERRIBLE) (<= quality-rating RATING_EXCELLENT)) ERR_INVALID_ORDER_DATA)
    
    ;; Record delivery confirmation
    (map-set delivery-confirmations
      { order-id: order-id }
      {
        confirmed-by: caller,
        confirmation-date: stacks-block-height,
        delivery-notes: delivery-notes,
        quality-rating: quality-rating,
        photos-hash: none
      }
    )
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order {
        status: ORDER_STATUS_DELIVERED,
        delivered-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Release payment to farmer
(define-public (release-payment (order-id uint))
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (payment (unwrap! (map-get? order-payments { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (escrow (unwrap! (map-get? escrow-balances { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only buyer can release payment or automatic release after timeout
    (asserts! (or 
      (is-eq caller (get buyer order))
      (> stacks-block-height (get locked-until escrow))
    ) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order) ORDER_STATUS_DELIVERED) ERR_DELIVERY_NOT_CONFIRMED)
    (asserts! (not (get payment-released payment)) ERR_ORDER_ALREADY_ACCEPTED)
    
    ;; Transfer payment to farmer
    (try! (as-contract (stx-transfer? (get total-amount order) tx-sender (get farmer order))))
    
    ;; Transfer platform fee to contract owner
    (try! (as-contract (stx-transfer? (get platform-fee order) tx-sender CONTRACT_OWNER)))
    
    ;; Update payment record
    (map-set order-payments
      { order-id: order-id }
      (merge payment {
        farmer-payout: (get total-amount order),
        payment-released: true
      })
    )
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order {
        status: ORDER_STATUS_COMPLETED,
        completed-at: (some stacks-block-height)
      })
    )
    
    ;; Clear escrow balance
    (map-set escrow-balances
      { order-id: order-id }
      (merge escrow { balance: u0 })
    )
    
    (ok true)
  )
)

;; Cancel order (before acceptance)
(define-public (cancel-order (order-id uint))
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (payment (unwrap! (map-get? order-payments { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (escrow (unwrap! (map-get? escrow-balances { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only buyer or farmer can cancel
    (asserts! (or (is-eq caller (get buyer order)) (is-eq caller (get farmer order))) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order) ORDER_STATUS_PENDING) ERR_ORDER_ALREADY_ACCEPTED)
    
    ;; Refund buyer (minus small cancellation fee)
    (let (
      (refund-amount (- (get balance escrow) (/ (get platform-fee order) u2)))
    )
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get buyer order))))
      (try! (as-contract (stx-transfer? (/ (get platform-fee order) u2) tx-sender CONTRACT_OWNER)))
    )
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order { status: ORDER_STATUS_CANCELLED })
    )
    
    ;; Clear escrow
    (map-set escrow-balances
      { order-id: order-id }
      (merge escrow { balance: u0 })
    )
    
    (ok true)
  )
)

;; File dispute
(define-public (file-dispute
  (order-id uint)
  (dispute-reason (string-ascii 500))
  (evidence (string-ascii 1000))
)
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only buyer or farmer can file dispute
    (asserts! (or (is-eq caller (get buyer order)) (is-eq caller (get farmer order))) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? order-disputes { order-id: order-id })) ERR_DISPUTE_EXISTS)
    
    ;; Create dispute record
    (map-set order-disputes
      { order-id: order-id }
      {
        disputed-by: caller,
        dispute-reason: dispute-reason,
        evidence: evidence,
        created-at: stacks-block-height,
        resolved: false,
        resolution: none
      }
    )
    
    ;; Update order status
    (map-set orders
      { order-id: order-id }
      (merge order { status: ORDER_STATUS_DISPUTED })
    )
    
    (ok true)
  )
)

;; Rate transaction
(define-public (rate-transaction
  (order-id uint)
  (rating uint)
  (review (string-ascii 500))
)
  (let (
    (order (unwrap! (map-get? orders { order-id: order-id }) ERR_ORDER_NOT_FOUND))
    (caller tx-sender)
  )
    ;; Only buyer or farmer can rate
    (asserts! (or (is-eq caller (get buyer order)) (is-eq caller (get farmer order))) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status order) ORDER_STATUS_COMPLETED) ERR_ORDER_NOT_ACCEPTED)
    (asserts! (and (>= rating RATING_TERRIBLE) (<= rating RATING_EXCELLENT)) ERR_INVALID_ORDER_DATA)
    (asserts! (is-none (map-get? transaction-ratings { order-id: order-id, rater: caller })) ERR_RATING_ALREADY_GIVEN)
    
    ;; Record rating
    (map-set transaction-ratings
      { order-id: order-id, rater: caller }
      {
        rating: rating,
        review: review,
        rating-date: stacks-block-height
      }
    )
    
    (ok true)
  )
)

;; read only functions

;; Get order information
(define-read-only (get-order-info (order-id uint))
  (map-get? orders { order-id: order-id })
)

;; Get order payment information
(define-read-only (get-order-payment (order-id uint))
  (map-get? order-payments { order-id: order-id })
)

;; Get dispute information
(define-read-only (get-dispute-info (order-id uint))
  (map-get? order-disputes { order-id: order-id })
)

;; Get delivery confirmation
(define-read-only (get-delivery-confirmation (order-id uint))
  (map-get? delivery-confirmations { order-id: order-id })
)

;; Get transaction rating
(define-read-only (get-transaction-rating (order-id uint) (rater principal))
  (map-get? transaction-ratings { order-id: order-id, rater: rater })
)

;; Get user trade history
(define-read-only (get-user-trade-history (user principal))
  (map-get? user-trade-history { user: user })
)

;; Get escrow balance
(define-read-only (get-escrow-balance (order-id uint))
  (map-get? escrow-balances { order-id: order-id })
)

;; Calculate order total with fees
(define-read-only (calculate-order-total (quantity uint) (price-per-unit uint))
  (let (
    (base-cost (* quantity price-per-unit))
    (platform-fee (/ (* base-cost (var-get platform-fee-rate)) u10000))
  )
    (ok { base-cost: base-cost, platform-fee: platform-fee, total-cost: (+ base-cost platform-fee) })
  )
)

;; Get next order ID
(define-read-only (get-next-order-id)
  (var-get next-order-id)
)

;; Check if order is active
(define-read-only (is-order-active (order-id uint))
  (match (map-get? orders { order-id: order-id })
    order (and
      (>= (get status order) ORDER_STATUS_ACCEPTED)
      (< (get status order) ORDER_STATUS_COMPLETED)
    )
    false
  )
)

;; private functions

;; Update user trade history
(define-private (update-trade-history (user principal) (order-id uint))
  (match (map-get? user-trade-history { user: user })
    existing-record (map-set user-trade-history
      { user: user }
      { order-ids: (unwrap-panic (as-max-len? (append (get order-ids existing-record) order-id) u100)) }
    )
    (map-set user-trade-history
      { user: user }
      { order-ids: (list order-id) }
    )
  )
)
