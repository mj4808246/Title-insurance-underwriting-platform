;; Title Underwriter
;; Real estate closing platform conducting title searches, identifying defects, clearing liens, and issuing insurance policies

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-not-licensed (err u105))
(define-constant err-invalid-risk-score (err u106))
(define-constant err-search-incomplete (err u107))
(define-constant err-defects-unresolved (err u108))

;; Status constants
(define-constant search-status-initiated u0)
(define-constant search-status-in-progress u1)
(define-constant search-status-completed u2)
(define-constant search-status-defects-found u3)

(define-constant defect-severity-minor u0)
(define-constant defect-severity-major u1)
(define-constant defect-severity-critical u2)

(define-constant defect-status-identified u0)
(define-constant defect-status-in-clearance u1)
(define-constant defect-status-resolved u2)

(define-constant lien-status-identified u0)
(define-constant lien-status-clearing u1)
(define-constant lien-status-cleared u2)

(define-constant policy-status-pending u0)
(define-constant policy-status-issued u1)
(define-constant policy-status-active u2)
(define-constant policy-status-cancelled u3)

;; Data Variables
(define-data-var title-company-count uint u0)
(define-data-var title-search-count uint u0)
(define-data-var policy-count uint u0)
(define-data-var total-defects-found uint u0)
(define-data-var total-liens-cleared uint u0)

;; Data Maps

;; Title company registration
(define-map title-companies
  { company-id: uint }
  {
    name: (string-ascii 100),
    admin: principal,
    license-number: (string-ascii 50),
    is-active: bool,
    searches-completed: uint,
    policies-issued: uint,
    registered-at: uint
  }
)

;; Company lookup by admin
(define-map company-admins
  { admin: principal }
  { company-id: uint }
)

;; Title search records
(define-map title-searches
  { search-id: uint }
  {
    property-address: (string-ascii 200),
    requestor: principal,
    company-id: uint,
    search-status: uint,
    examiner: (string-ascii 100),
    initiated-at: uint,
    completed-at: uint,
    defects-count: uint,
    liens-count: uint,
    risk-score: uint
  }
)

;; Title defects
(define-map title-defects
  { search-id: uint, defect-id: uint }
  {
    defect-type: (string-ascii 100),
    description: (string-ascii 300),
    severity: uint,
    status: uint,
    identified-at: uint,
    resolved-at: uint,
    resolution-notes: (string-ascii 200)
  }
)

;; Defect counter per search
(define-map search-defect-count
  { search-id: uint }
  { count: uint }
)

;; Lien records
(define-map liens
  { search-id: uint, lien-id: uint }
  {
    lien-holder: (string-ascii 100),
    lien-amount: uint,
    lien-type: (string-ascii 50),
    priority: uint,
    status: uint,
    filed-at: uint,
    cleared-at: uint
  }
)

;; Lien counter per search
(define-map search-lien-count
  { search-id: uint }
  { count: uint }
)

;; Insurance policies
(define-map policies
  { policy-id: uint }
  {
    search-id: uint,
    policy-number: (string-ascii 50),
    insured-party: principal,
    coverage-amount: uint,
    premium: uint,
    policy-type: (string-ascii 50),
    status: uint,
    issued-at: uint,
    company-id: uint
  }
)

;; Policy lookup by search
(define-map search-policies
  { search-id: uint }
  { policy-id: uint }
)

;; Public Functions

;; Register a title company
(define-public (register-title-company (name (string-ascii 100)) (license-number (string-ascii 50)))
  (let
    (
      (new-company-id (+ (var-get title-company-count) u1))
    )
    (asserts! (is-none (map-get? company-admins { admin: tx-sender })) err-already-exists)
    
    (map-set title-companies
      { company-id: new-company-id }
      {
        name: name,
        admin: tx-sender,
        license-number: license-number,
        is-active: true,
        searches-completed: u0,
        policies-issued: u0,
        registered-at: burn-block-height
      }
    )
    
    (map-set company-admins
      { admin: tx-sender }
      { company-id: new-company-id }
    )
    
    (var-set title-company-count new-company-id)
    (ok new-company-id)
  )
)

;; Initiate title search
(define-public (initiate-title-search (property-address (string-ascii 200)) (company-id uint) (examiner (string-ascii 100)))
  (let
    (
      (new-search-id (+ (var-get title-search-count) u1))
      (company (unwrap! (map-get? title-companies { company-id: company-id }) err-not-found))
    )
    (asserts! (get is-active company) err-not-licensed)
    
    (map-set title-searches
      { search-id: new-search-id }
      {
        property-address: property-address,
        requestor: tx-sender,
        company-id: company-id,
        search-status: search-status-initiated,
        examiner: examiner,
        initiated-at: burn-block-height,
        completed-at: u0,
        defects-count: u0,
        liens-count: u0,
        risk-score: u0
      }
    )
    
    (map-set search-defect-count { search-id: new-search-id } { count: u0 })
    (map-set search-lien-count { search-id: new-search-id } { count: u0 })
    
    (var-set title-search-count new-search-id)
    (ok new-search-id)
  )
)

;; Update search status
(define-public (update-search-status (search-id uint) (new-status uint))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    
    (map-set title-searches
      { search-id: search-id }
      (merge search { 
        search-status: new-status,
        completed-at: (if (is-eq new-status search-status-completed) burn-block-height (get completed-at search))
      })
    )
    
    (if (is-eq new-status search-status-completed)
      (map-set title-companies
        { company-id: (get company-id search) }
        (merge company { searches-completed: (+ (get searches-completed company) u1) })
      )
      true
    )
    
    (ok true)
  )
)

;; Document title defect
(define-public (document-defect 
  (search-id uint)
  (defect-type (string-ascii 100))
  (description (string-ascii 300))
  (severity uint))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
      (defect-count (default-to { count: u0 } (map-get? search-defect-count { search-id: search-id })))
      (new-defect-id (+ (get count defect-count) u1))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    (asserts! (<= severity defect-severity-critical) err-invalid-status)
    
    (map-set title-defects
      { search-id: search-id, defect-id: new-defect-id }
      {
        defect-type: defect-type,
        description: description,
        severity: severity,
        status: defect-status-identified,
        identified-at: burn-block-height,
        resolved-at: u0,
        resolution-notes: ""
      }
    )
    
    (map-set search-defect-count
      { search-id: search-id }
      { count: new-defect-id }
    )
    
    (map-set title-searches
      { search-id: search-id }
      (merge search { 
        defects-count: new-defect-id,
        search-status: search-status-defects-found
      })
    )
    
    (var-set total-defects-found (+ (var-get total-defects-found) u1))
    (ok new-defect-id)
  )
)

;; Update defect status
(define-public (update-defect-status 
  (search-id uint)
  (defect-id uint)
  (new-status uint)
  (resolution-notes (string-ascii 200)))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
      (defect (unwrap! (map-get? title-defects { search-id: search-id, defect-id: defect-id }) err-not-found))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    
    (map-set title-defects
      { search-id: search-id, defect-id: defect-id }
      (merge defect {
        status: new-status,
        resolved-at: (if (is-eq new-status defect-status-resolved) burn-block-height (get resolved-at defect)),
        resolution-notes: resolution-notes
      })
    )
    
    (ok true)
  )
)

;; Record lien
(define-public (record-lien
  (search-id uint)
  (lien-holder (string-ascii 100))
  (lien-amount uint)
  (lien-type (string-ascii 50))
  (priority uint))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
      (lien-count (default-to { count: u0 } (map-get? search-lien-count { search-id: search-id })))
      (new-lien-id (+ (get count lien-count) u1))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    
    (map-set liens
      { search-id: search-id, lien-id: new-lien-id }
      {
        lien-holder: lien-holder,
        lien-amount: lien-amount,
        lien-type: lien-type,
        priority: priority,
        status: lien-status-identified,
        filed-at: burn-block-height,
        cleared-at: u0
      }
    )
    
    (map-set search-lien-count
      { search-id: search-id }
      { count: new-lien-id }
    )
    
    (map-set title-searches
      { search-id: search-id }
      (merge search { liens-count: new-lien-id })
    )
    
    (ok new-lien-id)
  )
)

;; Update lien status
(define-public (update-lien-status (search-id uint) (lien-id uint) (new-status uint))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
      (lien (unwrap! (map-get? liens { search-id: search-id, lien-id: lien-id }) err-not-found))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    
    (map-set liens
      { search-id: search-id, lien-id: lien-id }
      (merge lien {
        status: new-status,
        cleared-at: (if (is-eq new-status lien-status-cleared) burn-block-height (get cleared-at lien))
      })
    )
    
    (if (is-eq new-status lien-status-cleared)
      (var-set total-liens-cleared (+ (var-get total-liens-cleared) u1))
      true
    )
    
    (ok true)
  )
)

;; Calculate risk score
(define-public (calculate-risk-score (search-id uint) (risk-score uint))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    (asserts! (<= risk-score u100) err-invalid-risk-score)
    
    (map-set title-searches
      { search-id: search-id }
      (merge search { risk-score: risk-score })
    )
    
    (ok true)
  )
)

;; Issue insurance policy
(define-public (issue-policy
  (search-id uint)
  (policy-number (string-ascii 50))
  (insured-party principal)
  (coverage-amount uint)
  (premium uint)
  (policy-type (string-ascii 50)))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id search) }) err-not-found))
      (new-policy-id (+ (var-get policy-count) u1))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    (asserts! (is-eq (get search-status search) search-status-completed) err-search-incomplete)
    
    (map-set policies
      { policy-id: new-policy-id }
      {
        search-id: search-id,
        policy-number: policy-number,
        insured-party: insured-party,
        coverage-amount: coverage-amount,
        premium: premium,
        policy-type: policy-type,
        status: policy-status-issued,
        issued-at: burn-block-height,
        company-id: (get company-id search)
      }
    )
    
    (map-set search-policies
      { search-id: search-id }
      { policy-id: new-policy-id }
    )
    
    (map-set title-companies
      { company-id: (get company-id search) }
      (merge company { policies-issued: (+ (get policies-issued company) u1) })
    )
    
    (var-set policy-count new-policy-id)
    (ok new-policy-id)
  )
)

;; Update policy status
(define-public (update-policy-status (policy-id uint) (new-status uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (company (unwrap! (map-get? title-companies { company-id: (get company-id policy) }) err-not-found))
    )
    (asserts! (is-eq (get admin company) tx-sender) err-unauthorized)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy { status: new-status })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get title company info
(define-read-only (get-company-info (company-id uint))
  (ok (unwrap! (map-get? title-companies { company-id: company-id }) err-not-found))
)

;; Get title search details
(define-read-only (get-search-details (search-id uint))
  (ok (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
)

;; Get defect info
(define-read-only (get-defect-info (search-id uint) (defect-id uint))
  (ok (unwrap! (map-get? title-defects { search-id: search-id, defect-id: defect-id }) err-not-found))
)

;; Get lien info
(define-read-only (get-lien-info (search-id uint) (lien-id uint))
  (ok (unwrap! (map-get? liens { search-id: search-id, lien-id: lien-id }) err-not-found))
)

;; Get policy info
(define-read-only (get-policy-info (policy-id uint))
  (ok (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
)

;; Get company by admin
(define-read-only (get-company-by-admin (admin principal))
  (ok (unwrap! (map-get? company-admins { admin: admin }) err-not-found))
)

;; Get policy by search
(define-read-only (get-policy-by-search (search-id uint))
  (ok (unwrap! (map-get? search-policies { search-id: search-id }) err-not-found))
)

;; Get search defect count
(define-read-only (get-search-defect-count (search-id uint))
  (ok (get count (default-to { count: u0 } (map-get? search-defect-count { search-id: search-id }))))
)

;; Get search lien count
(define-read-only (get-search-lien-count (search-id uint))
  (ok (get count (default-to { count: u0 } (map-get? search-lien-count { search-id: search-id }))))
)

;; Get total statistics
(define-read-only (get-total-companies)
  (ok (var-get title-company-count))
)

(define-read-only (get-total-searches)
  (ok (var-get title-search-count))
)

(define-read-only (get-total-policies)
  (ok (var-get policy-count))
)

(define-read-only (get-total-defects)
  (ok (var-get total-defects-found))
)

(define-read-only (get-total-liens-cleared)
  (ok (var-get total-liens-cleared))
)

;; Check if search is clear for policy issuance
(define-read-only (is-search-clear-for-policy (search-id uint))
  (let
    (
      (search (unwrap! (map-get? title-searches { search-id: search-id }) err-not-found))
    )
    (ok (and
      (is-eq (get search-status search) search-status-completed)
      (or
        (is-eq (get defects-count search) u0)
        (is-eq (get search-status search) search-status-completed)
      )
    ))
  )
)

