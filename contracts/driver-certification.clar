;; Driver Certification Contract
;; Manages driver certifications and training requirements

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-DRIVER-NOT-FOUND (err u201))
(define-constant ERR-CERTIFICATION-EXPIRED (err u202))
(define-constant ERR-INVALID-CERTIFICATION (err u203))
(define-constant ERR-TRAINING-REQUIRED (err u204))

;; Data Variables
(define-data-var next-driver-id uint u1)
(define-data-var certification-validity-period uint u52560) ;; ~1 year in blocks

;; Data Maps
(define-map drivers
  { driver-id: uint }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    phone: (string-ascii 20),
    email: (string-ascii 100),
    is-active: bool,
    registered-by: principal,
    registered-at: uint
  }
)

(define-map certifications
  { driver-id: uint, cert-type: (string-ascii 50) }
  {
    issued-at: uint,
    expires-at: uint,
    issuing-authority: (string-ascii 100),
    certification-level: uint,
    is-valid: bool
  }
)

(define-map training-records
  { driver-id: uint, training-id: uint }
  {
    training-type: (string-ascii 100),
    completed-at: uint,
    instructor: (string-ascii 100),
    score: uint,
    valid-until: uint
  }
)

(define-map performance-metrics
  { driver-id: uint }
  {
    total-trips: uint,
    incidents: uint,
    safety-score: uint,
    last-incident: uint,
    compliance-rating: uint
  }
)

(define-map authorized-certifiers
  { certifier: principal }
  { authorized: bool, authority-name: (string-ascii 100) }
)

;; Authorization Functions
(define-public (authorize-certifier (certifier principal) (authority-name (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set authorized-certifiers
      { certifier: certifier }
      { authorized: true, authority-name: authority-name }
    ))
  )
)

;; Driver Registration Functions
(define-public (register-driver
  (name (string-ascii 100))
  (license-number (string-ascii 50))
  (phone (string-ascii 20))
  (email (string-ascii 100))
)
  (let
    (
      (driver-id (var-get next-driver-id))
      (certifier-data (map-get? authorized-certifiers { certifier: tx-sender }))
    )
    (asserts! (is-some certifier-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! certifier-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)

    (map-set drivers
      { driver-id: driver-id }
      {
        name: name,
        license-number: license-number,
        phone: phone,
        email: email,
        is-active: true,
        registered-by: tx-sender,
        registered-at: block-height
      }
    )

    (map-set performance-metrics
      { driver-id: driver-id }
      {
        total-trips: u0,
        incidents: u0,
        safety-score: u100,
        last-incident: u0,
        compliance-rating: u100
      }
    )

    (var-set next-driver-id (+ driver-id u1))
    (ok driver-id)
  )
)

;; Certification Functions
(define-public (issue-certification
  (driver-id uint)
  (cert-type (string-ascii 50))
  (certification-level uint)
  (issuing-authority (string-ascii 100))
)
  (let
    (
      (certifier-data (map-get? authorized-certifiers { certifier: tx-sender }))
      (driver-data (map-get? drivers { driver-id: driver-id }))
      (expires-at (+ block-height (var-get certification-validity-period)))
    )
    (asserts! (is-some certifier-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! certifier-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some driver-data) ERR-DRIVER-NOT-FOUND)
    (asserts! (and (> certification-level u0) (< certification-level u6)) ERR-INVALID-CERTIFICATION)

    (ok (map-set certifications
      { driver-id: driver-id, cert-type: cert-type }
      {
        issued-at: block-height,
        expires-at: expires-at,
        issuing-authority: issuing-authority,
        certification-level: certification-level,
        is-valid: true
      }
    ))
  )
)

(define-public (renew-certification (driver-id uint) (cert-type (string-ascii 50)))
  (let
    (
      (certifier-data (map-get? authorized-certifiers { certifier: tx-sender }))
      (cert-data (map-get? certifications { driver-id: driver-id, cert-type: cert-type }))
      (new-expires-at (+ block-height (var-get certification-validity-period)))
    )
    (asserts! (is-some certifier-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! certifier-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some cert-data) ERR-CERTIFICATION-EXPIRED)

    (ok (map-set certifications
      { driver-id: driver-id, cert-type: cert-type }
      (merge (unwrap! cert-data ERR-CERTIFICATION-EXPIRED)
        { expires-at: new-expires-at, is-valid: true }
      )
    ))
  )
)

;; Training Functions
(define-public (record-training
  (driver-id uint)
  (training-id uint)
  (training-type (string-ascii 100))
  (instructor (string-ascii 100))
  (score uint)
)
  (let
    (
      (certifier-data (map-get? authorized-certifiers { certifier: tx-sender }))
      (driver-data (map-get? drivers { driver-id: driver-id }))
      (valid-until (+ block-height u26280)) ;; ~6 months
    )
    (asserts! (is-some certifier-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! certifier-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some driver-data) ERR-DRIVER-NOT-FOUND)
    (asserts! (<= score u100) ERR-INVALID-CERTIFICATION)

    (ok (map-set training-records
      { driver-id: driver-id, training-id: training-id }
      {
        training-type: training-type,
        completed-at: block-height,
        instructor: instructor,
        score: score,
        valid-until: valid-until
      }
    ))
  )
)

;; Performance Tracking
(define-public (update-performance-metrics
  (driver-id uint)
  (total-trips uint)
  (incidents uint)
  (safety-score uint)
)
  (let
    (
      (certifier-data (map-get? authorized-certifiers { certifier: tx-sender }))
      (current-metrics (map-get? performance-metrics { driver-id: driver-id }))
    )
    (asserts! (is-some certifier-data) ERR-NOT-AUTHORIZED)
    (asserts! (get authorized (unwrap! certifier-data ERR-NOT-AUTHORIZED)) ERR-NOT-AUTHORIZED)
    (asserts! (is-some current-metrics) ERR-DRIVER-NOT-FOUND)
    (asserts! (<= safety-score u100) ERR-INVALID-CERTIFICATION)

    (ok (map-set performance-metrics
      { driver-id: driver-id }
      {
        total-trips: total-trips,
        incidents: incidents,
        safety-score: safety-score,
        last-incident: (if (> incidents (get incidents (unwrap! current-metrics ERR-DRIVER-NOT-FOUND)))
                        block-height
                        (get last-incident (unwrap! current-metrics ERR-DRIVER-NOT-FOUND))),
        compliance-rating: (if (> safety-score u80) u100 u50)
      }
    ))
  )
)

;; Read-only Functions
(define-read-only (get-driver (driver-id uint))
  (map-get? drivers { driver-id: driver-id })
)

(define-read-only (get-certification (driver-id uint) (cert-type (string-ascii 50)))
  (map-get? certifications { driver-id: driver-id, cert-type: cert-type })
)

(define-read-only (is-certification-valid (driver-id uint) (cert-type (string-ascii 50)))
  (let
    (
      (cert-data (map-get? certifications { driver-id: driver-id, cert-type: cert-type }))
    )
    (match cert-data
      cert
      (and
        (get is-valid cert)
        (> (get expires-at cert) block-height)
      )
      false
    )
  )
)

(define-read-only (get-performance-metrics (driver-id uint))
  (map-get? performance-metrics { driver-id: driver-id })
)

(define-read-only (calculate-risk-score (driver-id uint))
  (let
    (
      (metrics (map-get? performance-metrics { driver-id: driver-id }))
    )
    (match metrics
      perf
      (let
        (
          (incident-rate (if (> (get total-trips perf) u0)
                          (/ (* (get incidents perf) u100) (get total-trips perf))
                          u0))
          (safety-factor (get safety-score perf))
        )
        (- u100 (+ incident-rate (- u100 safety-factor)))
      )
      u0
    )
  )
)
