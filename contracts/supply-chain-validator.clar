;; Supply Chain Tracking - Supply Chain Validator Contract
;; End-to-end transparency platform for product tracking and verification

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-partner (err u105))

;; Data Variables
(define-data-var product-counter uint u0)
(define-data-var movement-counter uint u0)
(define-data-var checkpoint-counter uint u0)

;; Data Maps

;; Product registry
(define-map products
  uint
  {
    manufacturer: principal,
    product-id: (string-ascii 100),
    product-name: (string-ascii 100),
    created-at: uint,
    is-active: bool,
    current-location: (string-ascii 100),
    current-status: (string-ascii 50)
  }
)

;; Movement records
(define-map movements
  uint
  {
    product-id: uint,
    from-location: (string-ascii 100),
    to-location: (string-ascii 100),
    moved-by: principal,
    timestamp: uint,
    status: (string-ascii 50)
  }
)

;; Checkpoint validations
(define-map checkpoints
  { product-id: uint, checkpoint-id: uint }
  {
    location: (string-ascii 100),
    validator: principal,
    validated-at: uint,
    passed: bool,
    notes: (string-ascii 200)
  }
)

;; Inventory tracking
(define-map inventory
  { product-id: uint, location: (string-ascii 100) }
  {
    quantity: uint,
    last-updated: uint,
    updated-by: principal
  }
)

;; Logistics partners
(define-map partners
  principal
  {
    partner-name: (string-ascii 100),
    partner-type: (string-ascii 50),
    registered-at: uint,
    is-active: bool,
    verified: bool
  }
)

;; Anomaly reports
(define-map anomalies
  uint
  {
    product-id: uint,
    reported-by: principal,
    anomaly-type: (string-ascii 50),
    description: (string-ascii 200),
    reported-at: uint,
    resolved: bool
  }
)

;; Product ownership tracking
(define-map product-history
  { product-id: uint, sequence: uint }
  {
    owner: principal,
    location: (string-ascii 100),
    timestamp: uint
  }
)

;; Private Functions

(define-private (is-partner (account principal))
  (match (map-get? partners account)
    partner (and (get is-active partner) (get verified partner))
    false
  )
)

(define-private (is-product-active (product-id uint))
  (match (map-get? products product-id)
    product (get is-active product)
    false
  )
)

(define-private (increment-product-counter)
  (let ((current (var-get product-counter)))
    (var-set product-counter (+ current u1))
    current
  )
)

(define-private (increment-movement-counter)
  (let ((current (var-get movement-counter)))
    (var-set movement-counter (+ current u1))
    current
  )
)

(define-private (increment-checkpoint-counter)
  (let ((current (var-get checkpoint-counter)))
    (var-set checkpoint-counter (+ current u1))
    current
  )
)

;; Public Functions

;; Register a new product
(define-public (register-product (product-id-str (string-ascii 100)) (product-name (string-ascii 100)) (initial-location (string-ascii 100)))
  (let ((product-id (increment-product-counter)))
    (if (not (is-partner tx-sender))
      err-not-partner
      (begin
        (map-set products product-id {
          manufacturer: tx-sender,
          product-id: product-id-str,
          product-name: product-name,
          created-at: stacks-block-height,
          is-active: true,
          current-location: initial-location,
          current-status: "manufactured"
        })
        (map-set product-history
          { product-id: product-id, sequence: u0 }
          {
            owner: tx-sender,
            location: initial-location,
            timestamp: stacks-block-height
          }
        )
        (ok product-id)
      )
    )
  )
)

;; Record product movement
(define-public (record-movement (product-id uint) (from-loc (string-ascii 100)) (to-loc (string-ascii 100)) (status (string-ascii 50)))
  (let ((movement-id (increment-movement-counter)))
    (if (not (is-partner tx-sender))
      err-not-partner
      (if (not (is-product-active product-id))
        err-not-found
        (begin
          (map-set movements movement-id {
            product-id: product-id,
            from-location: from-loc,
            to-location: to-loc,
            moved-by: tx-sender,
            timestamp: stacks-block-height,
            status: status
          })
          (match (map-get? products product-id)
            product (begin
              (map-set products product-id
                (merge product {
                  current-location: to-loc,
                  current-status: status
                })
              )
              (ok movement-id)
            )
            err-not-found
          )
        )
      )
    )
  )
)

;; Validate checkpoint
(define-public (validate-checkpoint (product-id uint) (location (string-ascii 100)) (passed bool) (notes (string-ascii 200)))
  (let ((checkpoint-id (increment-checkpoint-counter)))
    (if (not (is-partner tx-sender))
      err-not-partner
      (begin
        (map-set checkpoints
          { product-id: product-id, checkpoint-id: checkpoint-id }
          {
            location: location,
            validator: tx-sender,
            validated-at: stacks-block-height,
            passed: passed,
            notes: notes
          }
        )
        (ok checkpoint-id)
      )
    )
  )
)

;; Update inventory
(define-public (update-inventory (product-id uint) (location (string-ascii 100)) (quantity uint))
  (if (not (is-partner tx-sender))
    err-not-partner
    (begin
      (map-set inventory
        { product-id: product-id, location: location }
        {
          quantity: quantity,
          last-updated: stacks-block-height,
          updated-by: tx-sender
        }
      )
      (ok true)
    )
  )
)

;; Register logistics partner
(define-public (register-partner (partner principal) (partner-name (string-ascii 100)) (partner-type (string-ascii 50)))
  (if (not (is-eq tx-sender contract-owner))
    err-owner-only
    (if (is-some (map-get? partners partner))
      err-already-exists
      (begin
        (map-set partners partner {
          partner-name: partner-name,
          partner-type: partner-type,
          registered-at: stacks-block-height,
          is-active: true,
          verified: true
        })
        (ok true)
      )
    )
  )
)

;; Deactivate partner
(define-public (deactivate-partner (partner principal))
  (if (not (is-eq tx-sender contract-owner))
    err-owner-only
    (match (map-get? partners partner)
      partner-info (begin
        (map-set partners partner
          (merge partner-info { is-active: false })
        )
        (ok true)
      )
      err-not-found
    )
  )
)

;; Report anomaly
(define-public (report-anomaly (product-id uint) (anomaly-type (string-ascii 50)) (description (string-ascii 200)))
  (let ((anomaly-id (increment-checkpoint-counter)))
    (if (not (is-partner tx-sender))
      err-not-partner
      (begin
        (map-set anomalies anomaly-id {
          product-id: product-id,
          reported-by: tx-sender,
          anomaly-type: anomaly-type,
          description: description,
          reported-at: stacks-block-height,
          resolved: false
        })
        (ok anomaly-id)
      )
    )
  )
)

;; Resolve anomaly
(define-public (resolve-anomaly (anomaly-id uint))
  (if (not (is-eq tx-sender contract-owner))
    err-owner-only
    (match (map-get? anomalies anomaly-id)
      anomaly (begin
        (map-set anomalies anomaly-id
          (merge anomaly { resolved: true })
        )
        (ok true)
      )
      err-not-found
    )
  )
)

;; Deactivate product
(define-public (deactivate-product (product-id uint))
  (match (map-get? products product-id)
    product (if (or (is-eq tx-sender (get manufacturer product)) (is-eq tx-sender contract-owner))
      (begin
        (map-set products product-id
          (merge product { is-active: false })
        )
        (ok true)
      )
      err-unauthorized
    )
    err-not-found
  )
)

;; Read-only Functions

;; Get product information
(define-read-only (get-product-info (product-id uint))
  (ok (map-get? products product-id))
)

;; Get movement record
(define-read-only (get-movement (movement-id uint))
  (ok (map-get? movements movement-id))
)

;; Get checkpoint validation
(define-read-only (get-checkpoint (product-id uint) (checkpoint-id uint))
  (ok (map-get? checkpoints { product-id: product-id, checkpoint-id: checkpoint-id }))
)

;; Check inventory
(define-read-only (check-inventory (product-id uint) (location (string-ascii 100)))
  (ok (map-get? inventory { product-id: product-id, location: location }))
)

;; Verify partner credentials
(define-read-only (verify-partner (partner principal))
  (ok (is-partner partner))
)

;; Get current location
(define-read-only (get-current-location (product-id uint))
  (match (map-get? products product-id)
    product (ok (some (get current-location product)))
    (ok none)
  )
)

;; Get product status
(define-read-only (get-product-status (product-id uint))
  (match (map-get? products product-id)
    product (ok (some (get current-status product)))
    (ok none)
  )
)

;; Get partner info
(define-read-only (get-partner-info (partner principal))
  (ok (map-get? partners partner))
)

;; Get anomaly report
(define-read-only (get-anomaly (anomaly-id uint))
  (ok (map-get? anomalies anomaly-id))
)

;; Verify authenticity
(define-read-only (verify-authenticity (product-id uint))
  (match (map-get? products product-id)
    product (ok {
      is-authentic: true,
      is-active: (get is-active product),
      manufacturer: (get manufacturer product),
      created-at: (get created-at product)
    })
    (ok {
      is-authentic: false,
      is-active: false,
      manufacturer: contract-owner,
      created-at: u0
    })
  )
)

;; Get counters
(define-read-only (get-product-counter)
  (ok (var-get product-counter))
)

(define-read-only (get-movement-counter)
  (ok (var-get movement-counter))
)

(define-read-only (get-checkpoint-counter)
  (ok (var-get checkpoint-counter))
)

;; title: supply-chain-validator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

