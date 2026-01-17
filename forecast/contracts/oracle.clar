;; Forecast Oracle Smart Contract
;; Enables users to establish and engage in outcome prediction markets

;; Constants
(define-constant admin-address tx-sender)
(define-constant err-admin-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-choice (err u103))
(define-constant err-oracle-closed (err u104))
(define-constant err-oracle-not-closed (err u105))
(define-constant err-already-finalized (err u106))
(define-constant err-insufficient-stake (err u107))
(define-constant err-already-staked (err u108))
(define-constant err-no-payout (err u109))
(define-constant err-already-withdrawn (err u110))
(define-constant err-invalid-timeframe (err u111))
(define-constant err-invalid-query (err u112))

;; Minimum and maximum values
(define-constant min-stake-amount u1000000) ;; 1 STX in microSTX
(define-constant min-timeframe-blocks u144) ;; ~1 day
(define-constant max-timeframe-blocks u52560) ;; ~1 year
(define-constant service-fee-percent u2) ;; 2% fee

;; Data Variables
(define-data-var oracle-counter uint u0)
(define-data-var service-fee-reserve uint u0)

;; Data Maps
(define-map oracles
  uint
  {
    founder: principal,
    query: (string-ascii 256),
    launch-block: uint,
    deadline-block: uint,
    aggregate-pool: uint,
    choice-1-pool: uint,
    choice-2-pool: uint,
    choice-3-pool: uint,
    choice-4-pool: uint,
    is-finalized: bool,
    victor-choice: uint,
    state: (string-ascii 20)
  }
)

(define-map stakes
  {oracle-id: uint, staker: principal}
  {
    choice: uint,
    stake: uint,
    withdrawn: bool
  }
)

;; Read-only functions
(define-read-only (get-oracle (oracle-id uint))
  (map-get? oracles oracle-id)
)

(define-read-only (get-stake (oracle-id uint) (staker principal))
  (map-get? stakes {oracle-id: oracle-id, staker: staker})
)

(define-read-only (get-oracle-counter)
  (var-get oracle-counter)
)

(define-read-only (get-service-fee-reserve)
  (var-get service-fee-reserve)
)

(define-read-only (get-choice-pool (oracle-id uint) (choice uint))
  (match (map-get? oracles oracle-id)
    oracle (if (is-eq choice u1)
             (ok (get choice-1-pool oracle))
             (if (is-eq choice u2)
               (ok (get choice-2-pool oracle))
               (if (is-eq choice u3)
                 (ok (get choice-3-pool oracle))
                 (if (is-eq choice u4)
                   (ok (get choice-4-pool oracle))
                   err-invalid-choice))))
    err-not-found
  )
)

(define-read-only (calculate-potential-payout (oracle-id uint) (staker principal))
  (let (
    (oracle (unwrap! (map-get? oracles oracle-id) err-not-found))
    (stake-record (unwrap! (map-get? stakes {oracle-id: oracle-id, staker: staker}) err-not-found))
    (victor-choice (get victor-choice oracle))
    (staker-stake (get stake stake-record))
    (staker-choice (get choice stake-record))
  )
    (if (and (get is-finalized oracle) (is-eq staker-choice victor-choice))
      (let (
        (victor-pool (unwrap! (get-choice-pool oracle-id victor-choice) err-invalid-choice))
        (aggregate-pool (get aggregate-pool oracle))
        (fee-deduction (/ (* aggregate-pool service-fee-percent) u100))
        (payout-pool (- aggregate-pool fee-deduction))
      )
        (if (> victor-pool u0)
          (ok (/ (* staker-stake payout-pool) victor-pool))
          (ok u0)
        )
      )
      (ok u0)
    )
  )
)

;; Public functions
(define-public (create-oracle (query (string-ascii 256)) (timeframe-blocks uint))
  (let (
    (oracle-id (+ (var-get oracle-counter) u1))
    (current-block block-height)
    (validated-timeframe (asserts! (and (>= timeframe-blocks min-timeframe-blocks) 
                                       (<= timeframe-blocks max-timeframe-blocks)) 
                                  err-invalid-timeframe))
    (validated-query (asserts! (> (len query) u0) err-invalid-query))
    (deadline-block (+ current-block timeframe-blocks))
  )
    (map-set oracles oracle-id {
      founder: tx-sender,
      query: query,
      launch-block: current-block,
      deadline-block: deadline-block,
      aggregate-pool: u0,
      choice-1-pool: u0,
      choice-2-pool: u0,
      choice-3-pool: u0,
      choice-4-pool: u0,
      is-finalized: false,
      victor-choice: u0,
      state: "open"
    })
    (var-set oracle-counter oracle-id)
    (ok oracle-id)
  )
)

(define-public (place-stake (oracle-id uint) (choice uint) (stake uint))
  (let (
    (oracle (unwrap! (map-get? oracles oracle-id) err-not-found))
    (existing-stake (map-get? stakes {oracle-id: oracle-id, staker: tx-sender}))
  )
    (asserts! (is-none existing-stake) err-already-staked)
    (asserts! (and (>= choice u1) (<= choice u4)) err-invalid-choice)
    (asserts! (>= stake min-stake-amount) err-insufficient-stake)
    (asserts! (<= block-height (get deadline-block oracle)) err-oracle-closed)
    (asserts! (is-eq (get state oracle) "open") err-oracle-closed)
    
    (try! (stx-transfer? stake tx-sender (as-contract tx-sender)))
    
    (map-set stakes
      {oracle-id: oracle-id, staker: tx-sender}
      {
        choice: choice,
        stake: stake,
        withdrawn: false
      }
    )
    
    (map-set oracles oracle-id
      (merge oracle {
        aggregate-pool: (+ (get aggregate-pool oracle) stake),
        choice-1-pool: (if (is-eq choice u1) (+ (get choice-1-pool oracle) stake) (get choice-1-pool oracle)),
        choice-2-pool: (if (is-eq choice u2) (+ (get choice-2-pool oracle) stake) (get choice-2-pool oracle)),
        choice-3-pool: (if (is-eq choice u3) (+ (get choice-3-pool oracle) stake) (get choice-3-pool oracle)),
        choice-4-pool: (if (is-eq choice u4) (+ (get choice-4-pool oracle) stake) (get choice-4-pool oracle))
      })
    )
    
    (ok true)
  )
)

(define-public (close-oracle (oracle-id uint))
  (let (
    (oracle (unwrap! (map-get? oracles oracle-id) err-not-found))
  )
    (asserts! (is-eq tx-sender admin-address) err-admin-only)
    (asserts! (> block-height (get deadline-block oracle)) err-oracle-not-closed)
    (asserts! (is-eq (get state oracle) "open") err-already-finalized)
    
    (map-set oracles oracle-id
      (merge oracle {state: "closed"})
    )
    (ok true)
  )
)

(define-public (finalize-oracle (oracle-id uint) (victor-choice uint))
  (let (
    (oracle (unwrap! (map-get? oracles oracle-id) err-not-found))
    (validated-choice (asserts! (and (>= victor-choice u1) (<= victor-choice u4)) err-invalid-choice))
  )
    (asserts! (is-eq tx-sender admin-address) err-admin-only)
    (asserts! (is-eq (get state oracle) "closed") err-oracle-not-closed)
    (asserts! (not (get is-finalized oracle)) err-already-finalized)
    
    (let (
      (aggregate-pool (get aggregate-pool oracle))
      (fee-deduction (/ (* aggregate-pool service-fee-percent) u100))
    )
      (var-set service-fee-reserve (+ (var-get service-fee-reserve) fee-deduction))
      
      (map-set oracles oracle-id
        (merge oracle {
          is-finalized: true,
          victor-choice: victor-choice,
          state: "resolved"
        })
      )
      (ok true)
    )
  )
)

(define-public (claim-payout (oracle-id uint))
  (let (
    (oracle (unwrap! (map-get? oracles oracle-id) err-not-found))
    (stake-record (unwrap! (map-get? stakes {oracle-id: oracle-id, staker: tx-sender}) err-not-found))
    (validated-finalized (asserts! (get is-finalized oracle) err-oracle-not-closed))
    (victor-choice (get victor-choice oracle))
  )
    (asserts! (not (get withdrawn stake-record)) err-already-withdrawn)
    (asserts! (is-eq (get choice stake-record) victor-choice) err-no-payout)
    
    (let (
      (victor-pool (unwrap! (get-choice-pool oracle-id victor-choice) err-invalid-choice))
      (staker-stake (get stake stake-record))
      (aggregate-pool (get aggregate-pool oracle))
      (fee-deduction (/ (* aggregate-pool service-fee-percent) u100))
      (payout-pool (- aggregate-pool fee-deduction))
      (payout (if (> victor-pool u0)
                (/ (* staker-stake payout-pool) victor-pool)
                u0))
    )
      (asserts! (> payout u0) err-no-payout)
      
      (try! (as-contract (stx-transfer? payout tx-sender tx-sender)))
      
      (map-set stakes
        {oracle-id: oracle-id, staker: tx-sender}
        (merge stake-record {withdrawn: true})
      )
      
      (ok payout)
    )
  )
)

(define-public (withdraw-service-fees)
  (let (
    (reserve (var-get service-fee-reserve))
  )
    (asserts! (is-eq tx-sender admin-address) err-admin-only)
    (asserts! (> reserve u0) err-insufficient-stake)
    
    (try! (as-contract (stx-transfer? reserve tx-sender admin-address)))
    (var-set service-fee-reserve u0)
    (ok reserve)
  )
)