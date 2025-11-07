;; Gate Control Governance Contract
;; Vote-weighted schedules and emergency overrides for canal gate operations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-proposal (err u102))
(define-constant err-already-voted (err u103))
(define-constant err-proposal-not-found (err u104))
(define-constant err-voting-ended (err u105))
(define-constant err-insufficient-votes (err u106))
(define-constant err-not-executable (err u107))
(define-constant err-invalid-gate (err u108))
(define-constant err-invalid-schedule (err u109))

;; Data Variables
(define-data-var proposal-nonce uint u0)
(define-data-var emergency-authority principal contract-owner)
(define-data-var min-voting-threshold uint u100)
(define-data-var voting-period uint u1440) ;; ~10 days in blocks

;; Data Maps
(define-map proposals
  uint
  {
    gate-id: uint,
    proposer: principal,
    start-block: uint,
    end-block: uint,
    description: (string-ascii 256),
    created-at: uint,
    voting-deadline: uint,
    votes-for: uint,
    votes-against: uint,
    executed: bool,
    cancelled: bool
  }
)

(define-map votes
  { proposal-id: uint, voter: principal }
  { weight: uint, in-favor: bool }
)

(define-map gate-schedules
  uint
  {
    current-start: uint,
    current-end: uint,
    status: (string-ascii 20),
    last-updated: uint,
    approved-proposal: uint
  }
)

(define-map voter-weights
  principal
  uint
)

(define-map emergency-overrides
  uint
  {
    gate-id: uint,
    authorized-by: principal,
    override-block: uint,
    reason: (string-ascii 256),
    active: bool
  }
)

(define-data-var override-nonce uint u0)

;; Authorization Functions
(define-read-only (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-read-only (is-emergency-authority)
  (is-eq tx-sender (var-get emergency-authority))
)

;; Voter Weight Management
(define-public (set-voter-weight (voter principal) (weight uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set voter-weights voter weight))
  )
)

(define-read-only (get-voter-weight (voter principal))
  (default-to u0 (map-get? voter-weights voter))
)

;; Proposal Functions
(define-public (propose-schedule
    (gate-id uint)
    (start-block uint)
    (end-block uint)
    (description (string-ascii 256)))
  (let
    (
      (proposal-id (+ (var-get proposal-nonce) u1))
      (voter-weight (get-voter-weight tx-sender))
    )
    (asserts! (> voter-weight u0) err-not-authorized)
    (asserts! (> gate-id u0) err-invalid-gate)
    (asserts! (< start-block end-block) err-invalid-schedule)
    (asserts! (> end-block stacks-block-height) err-invalid-schedule)
    
    (map-set proposals proposal-id {
      gate-id: gate-id,
      proposer: tx-sender,
      start-block: start-block,
      end-block: end-block,
      description: description,
      created-at: stacks-block-height,
      voting-deadline: (+ stacks-block-height (var-get voting-period)),
      votes-for: u0,
      votes-against: u0,
      executed: false,
      cancelled: false
    })
    
    (var-set proposal-nonce proposal-id)
    (ok proposal-id)
  )
)

(define-public (cast-vote
    (proposal-id uint)
    (in-favor bool)
    (vote-weight uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
      (voter-max-weight (get-voter-weight tx-sender))
    )
    (asserts! (<= stacks-block-height (get voting-deadline proposal)) err-voting-ended)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) err-already-voted)
    (asserts! (<= vote-weight voter-max-weight) err-not-authorized)
    
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { weight: vote-weight, in-favor: in-favor }
    )
    
    (map-set proposals proposal-id
      (merge proposal {
        votes-for: (if in-favor
          (+ (get votes-for proposal) vote-weight)
          (get votes-for proposal)),
        votes-against: (if in-favor
          (get votes-against proposal)
          (+ (get votes-against proposal) vote-weight))
      })
    )
    
    (ok true)
  )
)

(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
    )
    (asserts! (> stacks-block-height (get voting-deadline proposal)) err-not-executable)
    (asserts! (not (get executed proposal)) err-not-executable)
    (asserts! (not (get cancelled proposal)) err-not-executable)
    (asserts! (>= (get votes-for proposal) (var-get min-voting-threshold)) err-insufficient-votes)
    (asserts! (> (get votes-for proposal) (get votes-against proposal)) err-insufficient-votes)
    
    (map-set gate-schedules (get gate-id proposal) {
      current-start: (get start-block proposal),
      current-end: (get end-block proposal),
      status: "active",
      last-updated: stacks-block-height,
      approved-proposal: proposal-id
    })
    
    (map-set proposals proposal-id (merge proposal { executed: true }))
    (ok true)
  )
)

;; Emergency Override Functions
(define-public (emergency-override
    (gate-id uint)
    (reason (string-ascii 256)))
  (let
    (
      (override-id (+ (var-get override-nonce) u1))
    )
    (asserts! (is-emergency-authority) err-not-authorized)
    (asserts! (> gate-id u0) err-invalid-gate)
    
    (map-set emergency-overrides override-id {
      gate-id: gate-id,
      authorized-by: tx-sender,
      override-block: stacks-block-height,
      reason: reason,
      active: true
    })
    
    (var-set override-nonce override-id)
    (ok override-id)
  )
)

(define-public (deactivate-override (override-id uint))
  (let
    (
      (override-data (unwrap! (map-get? emergency-overrides override-id) err-invalid-proposal))
    )
    (asserts! (is-emergency-authority) err-not-authorized)
    (map-set emergency-overrides override-id (merge override-data { active: false }))
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-gate-schedule (gate-id uint))
  (map-get? gate-schedules gate-id)
)

(define-read-only (get-override (override-id uint))
  (map-get? emergency-overrides override-id)
)

(define-read-only (get-current-proposal-id)
  (var-get proposal-nonce)
)

(define-read-only (get-voting-period)
  (var-get voting-period)
)

;; Administrative Functions
(define-public (set-emergency-authority (new-authority principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set emergency-authority new-authority))
  )
)

(define-public (set-voting-period (new-period uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set voting-period new-period))
  )
)

(define-public (set-min-voting-threshold (new-threshold uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set min-voting-threshold new-threshold))
  )
)

(define-public (cancel-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) err-proposal-not-found))
    )
    (asserts! (or (is-contract-owner) (is-eq tx-sender (get proposer proposal))) err-not-authorized)
    (asserts! (not (get executed proposal)) err-not-executable)
    (map-set proposals proposal-id (merge proposal { cancelled: true }))
    (ok true)
  )
)

;; title: gate-control-governance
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

