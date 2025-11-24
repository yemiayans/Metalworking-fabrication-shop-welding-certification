;; Welding Certification Coordinator Contract
;; Track welder certifications, document welding procedures, ensure code compliance,
;; coordinate testing, and maintain quality standards

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-welder-not-found (err u101))
(define-constant err-certification-not-found (err u102))
(define-constant err-wps-not-found (err u103))
(define-constant err-test-not-found (err u104))
(define-constant err-invalid-expiration (err u105))
(define-constant err-already-exists (err u106))
(define-constant err-invalid-status (err u107))
(define-constant err-invalid-input (err u108))

;; Certification status constants
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-suspended u3)
(define-constant status-pending u4)

;; Test result constants
(define-constant test-passed u1)
(define-constant test-failed u2)
(define-constant test-scheduled u3)

;; Data Variables
(define-data-var welder-count uint u0)
(define-data-var certification-count uint u0)
(define-data-var wps-count uint u0)
(define-data-var test-count uint u0)
(define-data-var compliance-officer principal contract-owner)

;; Data Maps

;; Welder profiles
(define-map welders
  { welder-id: uint }
  {
    name: (string-ascii 100),
    employee-id: (string-ascii 50),
    registered-by: principal,
    registration-date: uint,
    active: bool
  }
)

;; Welder certifications
(define-map certifications
  { certification-id: uint }
  {
    welder-id: uint,
    cert-type: (string-ascii 50),
    cert-process: (string-ascii 50),
    issuing-body: (string-ascii 100),
    issue-date: uint,
    expiration-date: uint,
    cert-number: (string-ascii 100),
    status: uint,
    renewed-count: uint
  }
)

;; Welding Procedure Specifications
(define-map wps-records
  { wps-id: uint }
  {
    wps-number: (string-ascii 50),
    welding-process: (string-ascii 50),
    base-material: (string-ascii 100),
    filler-material: (string-ascii 100),
    welding-code: (string-ascii 50),
    qualified-date: uint,
    revision: uint,
    created-by: principal,
    active: bool
  }
)

;; Qualification tests
(define-map qualification-tests
  { test-id: uint }
  {
    welder-id: uint,
    wps-id: uint,
    test-date: uint,
    test-type: (string-ascii 50),
    examiner: principal,
    result: uint,
    notes: (string-ascii 200),
    cert-awarded: (optional uint)
  }
)

;; WPS to Welder qualification mapping
(define-map welder-wps-qualified
  { welder-id: uint, wps-id: uint }
  {
    qualified: bool,
    qualification-date: uint,
    certification-id: uint
  }
)

;; Compliance records
(define-map compliance-checks
  { check-id: uint }
  {
    welder-id: uint,
    wps-id: uint,
    check-date: uint,
    checked-by: principal,
    compliant: bool,
    notes: (string-ascii 200)
  }
)

(define-data-var compliance-check-count uint u0)

;; Read-only functions

(define-read-only (get-welder (welder-id uint))
  (map-get? welders { welder-id: welder-id })
)

(define-read-only (get-certification (certification-id uint))
  (map-get? certifications { certification-id: certification-id })
)

(define-read-only (get-wps (wps-id uint))
  (map-get? wps-records { wps-id: wps-id })
)

(define-read-only (get-test (test-id uint))
  (map-get? qualification-tests { test-id: test-id })
)

(define-read-only (get-welder-count)
  (ok (var-get welder-count))
)

(define-read-only (get-certification-count)
  (ok (var-get certification-count))
)

(define-read-only (get-wps-count)
  (ok (var-get wps-count))
)

(define-read-only (get-test-count)
  (ok (var-get test-count))
)

(define-read-only (is-welder-qualified-for-wps (welder-id uint) (wps-id uint))
  (match (map-get? welder-wps-qualified { welder-id: welder-id, wps-id: wps-id })
    qualification (ok (get qualified qualification))
    (ok false)
  )
)

(define-read-only (get-compliance-officer)
  (ok (var-get compliance-officer))
)

(define-read-only (is-certification-valid (certification-id uint) (current-time uint))
  (match (map-get? certifications { certification-id: certification-id })
    cert
      (ok (and 
        (is-eq (get status cert) status-active)
        (> (get expiration-date cert) current-time)
      ))
    err-certification-not-found
  )
)

;; Private functions

(define-private (is-compliance-officer)
  (is-eq tx-sender (var-get compliance-officer))
)

(define-private (is-valid-status (status uint))
  (or 
    (is-eq status status-active)
    (or (is-eq status status-expired)
      (or (is-eq status status-suspended)
        (is-eq status status-pending)
      )
    )
  )
)

;; Public functions

;; Register a new welder
(define-public (register-welder (name (string-ascii 100)) (employee-id (string-ascii 50)))
  (let
    (
      (new-welder-id (+ (var-get welder-count) u1))
    )
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len employee-id) u0) err-invalid-input)
    
    (map-set welders
      { welder-id: new-welder-id }
      {
        name: name,
        employee-id: employee-id,
        registered-by: tx-sender,
        registration-date: block-height,
        active: true
      }
    )
    (var-set welder-count new-welder-id)
    (ok new-welder-id)
  )
)

;; Add certification for a welder
(define-public (add-certification
  (welder-id uint)
  (cert-type (string-ascii 50))
  (cert-process (string-ascii 50))
  (issuing-body (string-ascii 100))
  (issue-date uint)
  (expiration-date uint)
  (cert-number (string-ascii 100))
)
  (let
    (
      (new-cert-id (+ (var-get certification-count) u1))
    )
    (asserts! (is-some (map-get? welders { welder-id: welder-id })) err-welder-not-found)
    (asserts! (> expiration-date issue-date) err-invalid-expiration)
    (asserts! (> (len cert-type) u0) err-invalid-input)
    
    (map-set certifications
      { certification-id: new-cert-id }
      {
        welder-id: welder-id,
        cert-type: cert-type,
        cert-process: cert-process,
        issuing-body: issuing-body,
        issue-date: issue-date,
        expiration-date: expiration-date,
        cert-number: cert-number,
        status: status-active,
        renewed-count: u0
      }
    )
    (var-set certification-count new-cert-id)
    (ok new-cert-id)
  )
)

;; Renew an existing certification
(define-public (renew-certification
  (certification-id uint)
  (new-expiration-date uint)
  (new-cert-number (string-ascii 100))
)
  (match (map-get? certifications { certification-id: certification-id })
    cert
      (begin
        (asserts! (> new-expiration-date block-height) err-invalid-expiration)
        (map-set certifications
          { certification-id: certification-id }
          (merge cert {
            expiration-date: new-expiration-date,
            cert-number: new-cert-number,
            status: status-active,
            renewed-count: (+ (get renewed-count cert) u1)
          })
        )
        (ok true)
      )
    err-certification-not-found
  )
)

;; Update certification status
(define-public (update-certification-status (certification-id uint) (new-status uint))
  (begin
    (asserts! (is-compliance-officer) err-not-authorized)
    (asserts! (is-valid-status new-status) err-invalid-status)
    (match (map-get? certifications { certification-id: certification-id })
      cert
        (begin
          (map-set certifications
            { certification-id: certification-id }
            (merge cert { status: new-status })
          )
          (ok true)
        )
      err-certification-not-found
    )
  )
)

;; Create a Welding Procedure Specification
(define-public (create-wps
  (wps-number (string-ascii 50))
  (welding-process (string-ascii 50))
  (base-material (string-ascii 100))
  (filler-material (string-ascii 100))
  (welding-code (string-ascii 50))
)
  (let
    (
      (new-wps-id (+ (var-get wps-count) u1))
    )
    (asserts! (> (len wps-number) u0) err-invalid-input)
    (asserts! (> (len welding-process) u0) err-invalid-input)
    
    (map-set wps-records
      { wps-id: new-wps-id }
      {
        wps-number: wps-number,
        welding-process: welding-process,
        base-material: base-material,
        filler-material: filler-material,
        welding-code: welding-code,
        qualified-date: block-height,
        revision: u1,
        created-by: tx-sender,
        active: true
      }
    )
    (var-set wps-count new-wps-id)
    (ok new-wps-id)
  )
)

;; Schedule a qualification test
(define-public (schedule-qualification-test
  (welder-id uint)
  (wps-id uint)
  (test-date uint)
  (test-type (string-ascii 50))
)
  (let
    (
      (new-test-id (+ (var-get test-count) u1))
    )
    (asserts! (is-some (map-get? welders { welder-id: welder-id })) err-welder-not-found)
    (asserts! (is-some (map-get? wps-records { wps-id: wps-id })) err-wps-not-found)
    (asserts! (>= test-date block-height) err-invalid-input)
    
    (map-set qualification-tests
      { test-id: new-test-id }
      {
        welder-id: welder-id,
        wps-id: wps-id,
        test-date: test-date,
        test-type: test-type,
        examiner: tx-sender,
        result: test-scheduled,
        notes: "",
        cert-awarded: none
      }
    )
    (var-set test-count new-test-id)
    (ok new-test-id)
  )
)

;; Record test results
(define-public (record-test-result
  (test-id uint)
  (result uint)
  (notes (string-ascii 200))
  (cert-id (optional uint))
)
  (begin
    (asserts! (is-compliance-officer) err-not-authorized)
    (match (map-get? qualification-tests { test-id: test-id })
      test
        (begin
          (map-set qualification-tests
            { test-id: test-id }
            (merge test {
              result: result,
              notes: notes,
              cert-awarded: cert-id
            })
          )
          ;; If test passed, mark welder as qualified for WPS
          (if (is-eq result test-passed)
            (match cert-id
              certification-id
                (map-set welder-wps-qualified
                  { welder-id: (get welder-id test), wps-id: (get wps-id test) }
                  {
                    qualified: true,
                    qualification-date: block-height,
                    certification-id: certification-id
                  }
                )
              true
            )
            true
          )
          (ok true)
        )
      err-test-not-found
    )
  )
)

;; Perform compliance check
(define-public (perform-compliance-check
  (welder-id uint)
  (wps-id uint)
  (compliant bool)
  (notes (string-ascii 200))
)
  (let
    (
      (new-check-id (+ (var-get compliance-check-count) u1))
    )
    (asserts! (is-compliance-officer) err-not-authorized)
    (asserts! (is-some (map-get? welders { welder-id: welder-id })) err-welder-not-found)
    (asserts! (is-some (map-get? wps-records { wps-id: wps-id })) err-wps-not-found)
    
    (map-set compliance-checks
      { check-id: new-check-id }
      {
        welder-id: welder-id,
        wps-id: wps-id,
        check-date: block-height,
        checked-by: tx-sender,
        compliant: compliant,
        notes: notes
      }
    )
    (var-set compliance-check-count new-check-id)
    (ok new-check-id)
  )
)

;; Set compliance officer
(define-public (set-compliance-officer (new-officer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (var-set compliance-officer new-officer)
    (ok true)
  )
)

;; Deactivate welder
(define-public (deactivate-welder (welder-id uint))
  (begin
    (asserts! (is-compliance-officer) err-not-authorized)
    (match (map-get? welders { welder-id: welder-id })
      welder
        (begin
          (map-set welders
            { welder-id: welder-id }
            (merge welder { active: false })
          )
          (ok true)
        )
      err-welder-not-found
    )
  )
)

;; Revise WPS
(define-public (revise-wps (wps-id uint))
  (begin
    (asserts! (is-compliance-officer) err-not-authorized)
    (match (map-get? wps-records { wps-id: wps-id })
      wps
        (begin
          (map-set wps-records
            { wps-id: wps-id }
            (merge wps { 
              revision: (+ (get revision wps) u1),
              qualified-date: block-height
            })
          )
          (ok true)
        )
      err-wps-not-found
    )
  )
)

