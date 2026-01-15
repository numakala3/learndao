;; Village Education DAO Smart Contract
;; Manages scholarships, teacher payments, and community governance

;; ====================
;; CONSTANTS
;; ====================

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-member (err u101))
(define-constant err-insufficient-funds (err u102))
(define-constant err-invalid-proposal (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-proposal-expired (err u105))
(define-constant err-proposal-not-passed (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-not-teacher (err u108))
(define-constant err-not-student (err u109))
(define-constant err-scholarship-not-found (err u110))
(define-constant err-teacher-not-found (err u111))
(define-constant err-invalid-status (err u112))

(define-constant min-proposal-threshold u10)
(define-constant voting-period u1008) ;; ~1 week in blocks
(define-constant execution-delay u144) ;; ~1 day in blocks

;; ====================
;; DATA VARIABLES
;; ====================

(define-data-var treasury-balance uint u0)
(define-data-var total-members uint u0)
(define-data-var proposal-counter uint u0)
(define-data-var scholarship-counter uint u0)
(define-data-var teacher-counter uint u0)

;; ====================
;; DATA MAPS
;; ====================

;; Member management
(define-map members principal {
    joined-at: uint,
    is-active: bool,
    contribution-total: uint,
    voting-power: uint
})

;; Proposal system
(define-map proposals uint {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    amount: uint,
    recipient: principal,
    proposal-type: (string-ascii 20), ;; "scholarship" or "teacher-payment"
    created-at: uint,
    voting-ends-at: uint,
    execution-at: uint,
    yes-votes: uint,
    no-votes: uint,
    executed: bool,
    passed: bool
})

;; Voting records
(define-map votes {proposal-id: uint, voter: principal} {
    vote: bool, ;; true for yes, false for no
    voted-at: uint
})

;; Scholarship management
(define-map scholarships uint {
    student: principal,
    amount: uint,
    purpose: (string-ascii 200),
    created-at: uint,
    status: (string-ascii 20), ;; "pending", "approved", "distributed", "completed"
    proposal-id: uint
})

;; Teacher management
(define-map teachers principal {
    name: (string-ascii 50),
    subject: (string-ascii 30),
    monthly-salary: uint,
    joined-at: uint,
    is-active: bool,
    total-payments: uint,
    last-payment: uint
})

;; Teacher payment requests
(define-map payment-requests uint {
    teacher: principal,
    amount: uint,
    month: uint,
    year: uint,
    created-at: uint,
    status: (string-ascii 20), ;; "pending", "approved", "paid"
    proposal-id: uint
})

;; ====================
;; PUBLIC FUNCTIONS
;; ====================

;; Member Management
(define-public (register-member)
    (let ((caller tx-sender))
        (if (is-some (map-get? members caller))
            (err u113) ;; Already registered
            (begin
                (map-set members caller {
                    joined-at: stacks-block-height,
                    is-active: true,
                    contribution-total: u0,
                    voting-power: u1
                })
                (var-set total-members (+ (var-get total-members) u1))
                (ok true)))))

;; Contribute to treasury
(define-public (contribute-funds (amount uint))
    (let ((caller tx-sender)
          (member-data (unwrap! (map-get? members caller) err-not-member)))
        (if (<= amount u0)
            err-invalid-amount
            (begin
                (try! (stx-transfer? amount caller (as-contract tx-sender)))
                (var-set treasury-balance (+ (var-get treasury-balance) amount))
                (map-set members caller
                    (merge member-data {
                        contribution-total: (+ (get contribution-total member-data) amount),
                        voting-power: (+ (get voting-power member-data) (/ amount u100))
                    }))
                (ok amount)))))

;; Teacher Management
(define-public (register-teacher (name (string-ascii 50)) (subject (string-ascii 30)) (monthly-salary uint))
    (let ((caller tx-sender))
        (if (is-some (map-get? teachers caller))
            (err u114) ;; Already registered
            (begin
                (map-set teachers caller {
                    name: name,
                    subject: subject,
                    monthly-salary: monthly-salary,
                    joined-at: stacks-block-height,
                    is-active: true,
                    total-payments: u0,
                    last-payment: u0
                })
                (var-set teacher-counter (+ (var-get teacher-counter) u1))
                (ok true)))))

;; Proposal System
(define-public (create-scholarship-proposal 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (amount uint)
    (student principal))
    (let ((caller tx-sender)
          (member-data (unwrap! (map-get? members caller) err-not-member))
          (proposal-id (+ (var-get proposal-counter) u1)))
        (if (and (get is-active member-data) (> amount u0))
            (begin
                (map-set proposals proposal-id {
                    proposer: caller,
                    title: title,
                    description: description,
                    amount: amount,
                    recipient: student,
                    proposal-type: "scholarship",
                    created-at: stacks-block-height,
                    voting-ends-at: (+ stacks-block-height voting-period),
                    execution-at: (+ stacks-block-height voting-period execution-delay),
                    yes-votes: u0,
                    no-votes: u0,
                    executed: false,
                    passed: false
                })
                (var-set proposal-counter proposal-id)
                (ok proposal-id))
            err-invalid-proposal)))

(define-public (create-teacher-payment-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (amount uint)
    (teacher principal))
    (let ((caller tx-sender)
          (member-data (unwrap! (map-get? members caller) err-not-member))
          (teacher-data (unwrap! (map-get? teachers teacher) err-not-teacher))
          (proposal-id (+ (var-get proposal-counter) u1)))
        (if (and (get is-active member-data) (get is-active teacher-data) (> amount u0))
            (begin
                (map-set proposals proposal-id {
                    proposer: caller,
                    title: title,
                    description: description,
                    amount: amount,
                    recipient: teacher,
                    proposal-type: "teacher-payment",
                    created-at: stacks-block-height,
                    voting-ends-at: (+ stacks-block-height voting-period),
                    execution-at: (+ stacks-block-height voting-period execution-delay),
                    yes-votes: u0,
                    no-votes: u0,
                    executed: false,
                    passed: false
                })
                (var-set proposal-counter proposal-id)
                (ok proposal-id))
            err-invalid-proposal)))

;; Voting System
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
    (let ((caller tx-sender)
          (member-data (unwrap! (map-get? members caller) err-not-member))
          (proposal-data (unwrap! (map-get? proposals proposal-id) err-invalid-proposal))
          (vote-key {proposal-id: proposal-id, voter: caller})
          (voting-power (get voting-power member-data)))
        (if (and 
             (get is-active member-data)
             (<= stacks-block-height (get voting-ends-at proposal-data))
             (is-none (map-get? votes vote-key)))
            (begin
                (map-set votes vote-key {
                    vote: vote,
                    voted-at: stacks-block-height
                })
                (if vote
                    (map-set proposals proposal-id
                        (merge proposal-data {
                            yes-votes: (+ (get yes-votes proposal-data) voting-power)
                        }))
                    (map-set proposals proposal-id
                        (merge proposal-data {
                            no-votes: (+ (get no-votes proposal-data) voting-power)
                        })))
                (ok true))
            (if (is-some (map-get? votes vote-key))
                err-already-voted
                err-proposal-expired))))

;; Execute proposals
(define-public (execute-proposal (proposal-id uint))
    (let ((proposal-data (unwrap! (map-get? proposals proposal-id) err-invalid-proposal)))
        (if (and 
             (>= stacks-block-height (get execution-at proposal-data))
             (not (get executed proposal-data))
             (> (get yes-votes proposal-data) (get no-votes proposal-data))
             (>= (get yes-votes proposal-data) min-proposal-threshold))
            (let ((amount (get amount proposal-data))
                  (recipient (get recipient proposal-data))
                  (proposal-type (get proposal-type proposal-data)))
                (if (>= (var-get treasury-balance) amount)
                    (begin
                        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
                        (var-set treasury-balance (- (var-get treasury-balance) amount))
                        (map-set proposals proposal-id
                            (merge proposal-data {
                                executed: true,
                                passed: true
                            }))
                        ;; Update specific records based on proposal type
                        (unwrap-panic (if (is-eq proposal-type "scholarship")
                            (create-scholarship-record recipient amount proposal-id)
                            (update-teacher-payment recipient amount)))
                        (ok true))
                    err-insufficient-funds))
            err-proposal-not-passed)))

;; ====================
;; PRIVATE FUNCTIONS
;; ====================

(define-private (create-scholarship-record (student principal) (amount uint) (proposal-id uint))
    (let ((scholarship-id (+ (var-get scholarship-counter) u1)))
        (map-set scholarships scholarship-id {
            student: student,
            amount: amount,
            purpose: "Education funding",
            created-at: stacks-block-height,
            status: "distributed",
            proposal-id: proposal-id
        })
        (var-set scholarship-counter scholarship-id)
        (ok true)))

(define-private (update-teacher-payment (teacher principal) (amount uint))
    (let ((teacher-data (unwrap! (map-get? teachers teacher) err-not-teacher)))
        (map-set teachers teacher
            (merge teacher-data {
                total-payments: (+ (get total-payments teacher-data) amount),
                last-payment: stacks-block-height
            }))
        (ok true)))

;; ====================
;; READ-ONLY FUNCTIONS
;; ====================

(define-read-only (get-treasury-balance)
    (var-get treasury-balance))

(define-read-only (get-total-members)
    (var-get total-members))

(define-read-only (get-member (member principal))
    (map-get? members member))

(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id))

(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes {proposal-id: proposal-id, voter: voter}))

(define-read-only (get-teacher (teacher principal))
    (map-get? teachers teacher))

(define-read-only (get-scholarship (scholarship-id uint))
    (map-get? scholarships scholarship-id))

(define-read-only (get-proposal-counter)
    (var-get proposal-counter))

(define-read-only (get-scholarship-counter)
    (var-get scholarship-counter))

(define-read-only (get-teacher-counter)
    (var-get teacher-counter))

(define-read-only (is-proposal-passed (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal-data (and 
            (> (get yes-votes proposal-data) (get no-votes proposal-data))
            (>= (get yes-votes proposal-data) min-proposal-threshold))
        false))

(define-read-only (can-execute-proposal (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal-data (and
            (>= stacks-block-height (get execution-at proposal-data))
            (not (get executed proposal-data))
            (is-proposal-passed proposal-id)
            (>= (var-get treasury-balance) (get amount proposal-data)))
        false))

;; ====================
;; ADMIN FUNCTIONS
;; ====================

(define-public (update-member-status (member principal) (is-active bool))
    (if (is-eq tx-sender contract-owner)
        (match (map-get? members member)
            member-data (begin
                (map-set members member
                    (merge member-data {is-active: is-active}))
                (ok true))
            err-not-member)
        err-owner-only))

(define-public (emergency-withdraw (amount uint) (recipient principal))
    (if (is-eq tx-sender contract-owner)
        (if (<= amount (var-get treasury-balance))
            (begin
                (try! (as-contract (stx-transfer? amount tx-sender recipient)))
                (var-set treasury-balance (- (var-get treasury-balance) amount))
                (ok true))
            err-insufficient-funds)
        err-owner-only))


