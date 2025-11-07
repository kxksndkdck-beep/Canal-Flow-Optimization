;; Performance Bounties Contract
;; Bounties for reducing losses vs baseline flow models

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized (err u201))
(define-constant err-invalid-bounty (err u202))
(define-constant err-bounty-not-found (err u203))
(define-constant err-already-claimed (err u204))
(define-constant err-insufficient-performance (err u205))
(define-constant err-invalid-gate (err u206))
(define-constant err-bounty-expired (err u207))
(define-constant err-bounty-not-ready (err u208))
(define-constant err-insufficient-funds (err u209))
(define-constant err-invalid-metrics (err u210))

;; Data Variables
(define-data-var bounty-nonce uint u0)
(define-data-var performance-evaluator principal contract-owner)
(define-data-var total-bounty-pool uint u0)

;; Data Maps
(define-map bounties
  uint
  {
    gate-id: uint,
    creator: principal,
    reward-amount: uint,
    target-efficiency: uint,
    baseline-loss: uint,
    evaluation-period: uint,
    created-at: uint,
    expires-at: uint,
    claimed: bool,
    claimer: (optional principal),
    actual-efficiency: uint
  }
)

(define-map gate-performance
  uint
  {
    total-flow: uint,
    measured-loss: uint,
    efficiency-rate: uint,
    last-updated: uint,
    measurement-count: uint
  }
)

(define-map performance-records
  { gate-id: uint, block-height: uint }
  {
    flow-volume: uint,
    loss-amount: uint,
    efficiency: uint,
    recorded-by: principal
  }
)

(define-map bounty-claims
  { bounty-id: uint, claimer: principal }
  {
    claim-block: uint,
    achieved-efficiency: uint,
    reward-received: uint,
    verified: bool
  }
)

(define-map authorized-recorders
  principal
  bool
)

;; Authorization Functions
(define-read-only (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-read-only (is-performance-evaluator)
  (is-eq tx-sender (var-get performance-evaluator))
)

(define-read-only (is-authorized-recorder)
  (default-to false (map-get? authorized-recorders tx-sender))
)

;; Recorder Management
(define-public (authorize-recorder (recorder principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set authorized-recorders recorder true))
  )
)

(define-public (revoke-recorder (recorder principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set authorized-recorders recorder false))
  )
)

;; Bounty Management Functions
(define-public (create-bounty
    (gate-id uint)
    (reward-amount uint)
    (target-efficiency uint)
    (baseline-loss uint)
    (evaluation-period uint))
  (let
    (
      (bounty-id (+ (var-get bounty-nonce) u1))
    )
    (asserts! (> gate-id u0) err-invalid-gate)
    (asserts! (> reward-amount u0) err-invalid-bounty)
    (asserts! (and (> target-efficiency u0) (<= target-efficiency u100)) err-invalid-bounty)
    (asserts! (> evaluation-period u0) err-invalid-bounty)
    
    (try! (stx-transfer? reward-amount tx-sender (as-contract tx-sender)))
    
    (map-set bounties bounty-id {
      gate-id: gate-id,
      creator: tx-sender,
      reward-amount: reward-amount,
      target-efficiency: target-efficiency,
      baseline-loss: baseline-loss,
      evaluation-period: evaluation-period,
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height evaluation-period),
      claimed: false,
      claimer: none,
      actual-efficiency: u0
    })
    
    (var-set bounty-nonce bounty-id)
    (var-set total-bounty-pool (+ (var-get total-bounty-pool) reward-amount))
    (ok bounty-id)
  )
)

;; Performance Recording
(define-public (record-performance
    (gate-id uint)
    (flow-volume uint)
    (loss-amount uint))
  (let
    (
      (current-perf (default-to
        { total-flow: u0, measured-loss: u0, efficiency-rate: u0, last-updated: u0, measurement-count: u0 }
        (map-get? gate-performance gate-id)))
      (new-total-flow (+ (get total-flow current-perf) flow-volume))
      (new-total-loss (+ (get measured-loss current-perf) loss-amount))
      (efficiency (if (> new-total-flow u0)
        (/ (* (- new-total-flow new-total-loss) u100) new-total-flow)
        u0))
    )
    (asserts! (is-authorized-recorder) err-not-authorized)
    (asserts! (> gate-id u0) err-invalid-gate)
    (asserts! (> flow-volume u0) err-invalid-metrics)
    (asserts! (<= loss-amount flow-volume) err-invalid-metrics)
    
    (map-set performance-records
      { gate-id: gate-id, block-height: stacks-block-height }
      {
        flow-volume: flow-volume,
        loss-amount: loss-amount,
        efficiency: (if (> flow-volume u0)
          (/ (* (- flow-volume loss-amount) u100) flow-volume)
          u0),
        recorded-by: tx-sender
      }
    )
    
    (map-set gate-performance gate-id {
      total-flow: new-total-flow,
      measured-loss: new-total-loss,
      efficiency-rate: efficiency,
      last-updated: stacks-block-height,
      measurement-count: (+ (get measurement-count current-perf) u1)
    })
    
    (ok efficiency)
  )
)

;; Bounty Claiming
(define-public (claim-bounty (bounty-id uint))
  (let
    (
      (bounty (unwrap! (map-get? bounties bounty-id) err-bounty-not-found))
      (gate-perf (unwrap! (map-get? gate-performance (get gate-id bounty)) err-invalid-bounty))
      (achieved-efficiency (get efficiency-rate gate-perf))
    )
    (asserts! (not (get claimed bounty)) err-already-claimed)
    (asserts! (>= stacks-block-height (get expires-at bounty)) err-bounty-not-ready)
    (asserts! (>= achieved-efficiency (get target-efficiency bounty)) err-insufficient-performance)
    
    (try! (as-contract (stx-transfer? (get reward-amount bounty) tx-sender (get creator bounty))))
    (try! (as-contract (stx-transfer? (get reward-amount bounty) tx-sender tx-sender)))
    
    (map-set bounties bounty-id
      (merge bounty {
        claimed: true,
        claimer: (some tx-sender),
        actual-efficiency: achieved-efficiency
      })
    )
    
    (map-set bounty-claims
      { bounty-id: bounty-id, claimer: tx-sender }
      {
        claim-block: stacks-block-height,
        achieved-efficiency: achieved-efficiency,
        reward-received: (get reward-amount bounty),
        verified: true
      }
    )
    
    (var-set total-bounty-pool (- (var-get total-bounty-pool) (get reward-amount bounty)))
    (ok (get reward-amount bounty))
  )
)

(define-public (evaluate-and-claim (bounty-id uint) (claimer principal))
  (let
    (
      (bounty (unwrap! (map-get? bounties bounty-id) err-bounty-not-found))
      (gate-perf (unwrap! (map-get? gate-performance (get gate-id bounty)) err-invalid-bounty))
      (achieved-efficiency (get efficiency-rate gate-perf))
    )
    (asserts! (is-performance-evaluator) err-not-authorized)
    (asserts! (not (get claimed bounty)) err-already-claimed)
    (asserts! (>= stacks-block-height (get expires-at bounty)) err-bounty-not-ready)
    (asserts! (>= achieved-efficiency (get target-efficiency bounty)) err-insufficient-performance)
    
    (try! (as-contract (stx-transfer? (get reward-amount bounty) tx-sender claimer)))
    
    (map-set bounties bounty-id
      (merge bounty {
        claimed: true,
        claimer: (some claimer),
        actual-efficiency: achieved-efficiency
      })
    )
    
    (map-set bounty-claims
      { bounty-id: bounty-id, claimer: claimer }
      {
        claim-block: stacks-block-height,
        achieved-efficiency: achieved-efficiency,
        reward-received: (get reward-amount bounty),
        verified: true
      }
    )
    
    (var-set total-bounty-pool (- (var-get total-bounty-pool) (get reward-amount bounty)))
    (ok (get reward-amount bounty))
  )
)

;; Read-Only Functions
(define-read-only (get-bounty (bounty-id uint))
  (map-get? bounties bounty-id)
)

(define-read-only (get-gate-performance (gate-id uint))
  (map-get? gate-performance gate-id)
)

(define-read-only (get-performance-record (gate-id uint) (block uint))
  (map-get? performance-records { gate-id: gate-id, block-height: block })
)

(define-read-only (get-bounty-claim (bounty-id uint) (claimer principal))
  (map-get? bounty-claims { bounty-id: bounty-id, claimer: claimer })
)

(define-read-only (get-current-bounty-id)
  (var-get bounty-nonce)
)

(define-read-only (get-total-bounty-pool)
  (var-get total-bounty-pool)
)

(define-read-only (calculate-loss-reduction (baseline uint) (actual uint))
  (if (> baseline actual)
    (ok (/ (* (- baseline actual) u100) baseline))
    (ok u0)
  )
)

;; Administrative Functions
(define-public (set-performance-evaluator (new-evaluator principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set performance-evaluator new-evaluator))
  )
)

(define-public (cancel-bounty (bounty-id uint))
  (let
    (
      (bounty (unwrap! (map-get? bounties bounty-id) err-bounty-not-found))
    )
    (asserts! (or (is-contract-owner) (is-eq tx-sender (get creator bounty))) err-not-authorized)
    (asserts! (not (get claimed bounty)) err-already-claimed)
    (asserts! (< stacks-block-height (get expires-at bounty)) err-bounty-expired)
    
    (try! (as-contract (stx-transfer? (get reward-amount bounty) tx-sender (get creator bounty))))
    
    (map-set bounties bounty-id (merge bounty { claimed: true }))
    (var-set total-bounty-pool (- (var-get total-bounty-pool) (get reward-amount bounty)))
    (ok true)
  )
)

(define-public (withdraw-expired-bounty (bounty-id uint))
  (let
    (
      (bounty (unwrap! (map-get? bounties bounty-id) err-bounty-not-found))
    )
    (asserts! (is-eq tx-sender (get creator bounty)) err-not-authorized)
    (asserts! (not (get claimed bounty)) err-already-claimed)
    (asserts! (>= stacks-block-height (+ (get expires-at bounty) u1440)) err-bounty-not-ready)
    
    (try! (as-contract (stx-transfer? (get reward-amount bounty) tx-sender (get creator bounty))))
    
    (map-set bounties bounty-id (merge bounty { claimed: true }))
    (var-set total-bounty-pool (- (var-get total-bounty-pool) (get reward-amount bounty)))
    (ok true)
  )
)

;; title: performance-bounties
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

