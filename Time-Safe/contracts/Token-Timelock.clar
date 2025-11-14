;; Timesafe: Complete STX locking contract with transfer rights

;; Constants
(define-constant contract-owner tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-AMOUNT (err u101))
(define-constant ERR-INVALID-UNLOCK-HEIGHT (err u102))
(define-constant ERR-LOCK-NOT-FOUND (err u103))
(define-constant ERR-STILL-LOCKED (err u104))
(define-constant ERR-ALREADY-CLAIMED (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-TRANSFER-FAILED (err u107))
(define-constant ERR-INVALID-RECIPIENT (err u108))
(define-constant ERR-NO-PENALTY-SET (err u109))
(define-constant ERR-PENALTY-TOO-HIGH (err u110))

;; Data Variables
(define-data-var lock-nonce uint u0)
(define-data-var total-locked uint u0)
(define-data-var early-unlock-enabled bool true)
(define-data-var default-penalty-bps uint u1000)

;; Data Maps
(define-map locks
    { lock-id: uint }
    {
        owner: principal,
        amount: uint,
        unlock-height: uint,
        claimed: bool,
        created-at: uint
    }
)

(define-map user-lock-ids
    { user: principal }
    { lock-ids: (list 200 uint) }
)

(define-map lock-beneficiaries
    { lock-id: uint }
    { beneficiary: principal }
)

(define-map custom-penalties
    { lock-id: uint }
    { penalty-bps: uint }
)

;; Private Functions
(define-private (is-valid-amount (amount uint))
    (> amount u0)
)

(define-private (calculate-penalty (amount uint) (penalty-bps uint))
    (/ (* amount penalty-bps) u10000)
)

(define-private (add-lock-to-user (user principal) (lock-id uint))
    (let (
        (current-locks (default-to { lock-ids: (list) } (map-get? user-lock-ids { user: user })))
    )
        (map-set user-lock-ids
            { user: user }
            { lock-ids: (unwrap-panic (as-max-len? (append (get lock-ids current-locks) lock-id) u200)) }
        )
    )
)

;; Read-Only Functions
(define-read-only (get-lock (lock-id uint))
    (map-get? locks { lock-id: lock-id })
)

(define-read-only (get-user-locks (user principal))
    (map-get? user-lock-ids { user: user })
)

(define-read-only (get-lock-beneficiary (lock-id uint))
    (map-get? lock-beneficiaries { lock-id: lock-id })
)

(define-read-only (get-total-locked)
    (ok (var-get total-locked))
)

(define-read-only (get-lock-nonce)
    (ok (var-get lock-nonce))
)

(define-read-only (is-lock-unlocked (lock-id uint))
    (match (map-get? locks { lock-id: lock-id })
        lock-data (ok (>= stacks-block-height (get unlock-height lock-data)))
        (ok false)
    )
)

(define-read-only (get-penalty-amount (lock-id uint))
    (match (map-get? locks { lock-id: lock-id })
        lock-data 
            (let (
                (penalty-bps (default-to (var-get default-penalty-bps) 
                    (get penalty-bps (map-get? custom-penalties { lock-id: lock-id }))))
            )
                (ok (calculate-penalty (get amount lock-data) penalty-bps))
            )
        ERR-LOCK-NOT-FOUND
    )
)

(define-read-only (get-early-unlock-status)
    (ok (var-get early-unlock-enabled))
)

(define-read-only (get-default-penalty)
    (ok (var-get default-penalty-bps))
)

(define-read-only (get-current-block-height)
    (ok stacks-block-height)
)

;; Public Functions
(define-public (create-lock (amount uint) (unlock-height uint))
    (let (
        (lock-id (+ (var-get lock-nonce) u1))
        (sender tx-sender)
        (current-height stacks-block-height)
    )
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (> unlock-height current-height) ERR-INVALID-UNLOCK-HEIGHT)
        
        (try! (stx-transfer? amount sender (as-contract tx-sender)))
        
        (map-set locks
            { lock-id: lock-id }
            {
                owner: sender,
                amount: amount,
                unlock-height: unlock-height,
                claimed: false,
                created-at: current-height
            }
        )
        
        (add-lock-to-user sender lock-id)
        (var-set lock-nonce lock-id)
        (var-set total-locked (+ (var-get total-locked) amount))
        
        (ok lock-id)
    )
)

(define-public (claim-lock (lock-id uint))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
        (beneficiary-data (map-get? lock-beneficiaries { lock-id: lock-id }))
        (beneficiary (default-to (get owner lock-data) (get beneficiary beneficiary-data)))
        (current-height stacks-block-height)
        (amount (get amount lock-data))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (is-eq tx-sender beneficiary) ERR-NOT-AUTHORIZED)
        (asserts! (not (get claimed lock-data)) ERR-ALREADY-CLAIMED)
        (asserts! (>= current-height (get unlock-height lock-data)) ERR-STILL-LOCKED)
        
        (try! (as-contract (stx-transfer? amount tx-sender beneficiary)))
        
        (map-set locks
            { lock-id: lock-id }
            (merge lock-data { claimed: true })
        )
        
        (var-set total-locked (- (var-get total-locked) amount))
        
        (ok true)
    )
)

(define-public (early-unlock (lock-id uint))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
        (penalty-data (map-get? custom-penalties { lock-id: lock-id }))
        (penalty-bps (default-to (var-get default-penalty-bps) (get penalty-bps penalty-data)))
        (amount (get amount lock-data))
        (penalty-amount (calculate-penalty amount penalty-bps))
        (return-amount (- amount penalty-amount))
        (current-height stacks-block-height)
        (owner (get owner lock-data))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (var-get early-unlock-enabled) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq tx-sender owner) ERR-NOT-AUTHORIZED)
        (asserts! (not (get claimed lock-data)) ERR-ALREADY-CLAIMED)
        (asserts! (< current-height (get unlock-height lock-data)) ERR-NOT-AUTHORIZED)
        
        (try! (as-contract (stx-transfer? return-amount tx-sender owner)))
        (try! (as-contract (stx-transfer? penalty-amount tx-sender contract-owner)))
        
        (map-set locks
            { lock-id: lock-id }
            (merge lock-data { claimed: true })
        )
        
        (var-set total-locked (- (var-get total-locked) amount))
        
        (ok return-amount)
    )
)

(define-public (transfer-lock (lock-id uint) (new-owner principal))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
        (current-locks (default-to { lock-ids: (list) } (map-get? user-lock-ids { user: tx-sender })))
        (new-owner-locks (default-to { lock-ids: (list) } (map-get? user-lock-ids { user: new-owner })))
        (filtered-locks (filter filter-lock-id (get lock-ids current-locks)))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (is-eq tx-sender (get owner lock-data)) ERR-NOT-AUTHORIZED)
        (asserts! (not (get claimed lock-data)) ERR-ALREADY-CLAIMED)
        (asserts! (not (is-eq new-owner contract-owner)) ERR-INVALID-RECIPIENT)
        
        (map-set locks
            { lock-id: lock-id }
            (merge lock-data { owner: new-owner })
        )
        
        (map-set user-lock-ids
            { user: tx-sender }
            { lock-ids: filtered-locks }
        )
        
        (map-set user-lock-ids
            { user: new-owner }
            { lock-ids: (unwrap-panic (as-max-len? (append (get lock-ids new-owner-locks) lock-id) u200)) }
        )
        
        (ok true)
    )
)

(define-public (set-beneficiary (lock-id uint) (beneficiary principal))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (is-eq tx-sender (get owner lock-data)) ERR-NOT-AUTHORIZED)
        (asserts! (not (get claimed lock-data)) ERR-ALREADY-CLAIMED)
        (asserts! (not (is-eq beneficiary contract-owner)) ERR-INVALID-RECIPIENT)
        
        (map-set lock-beneficiaries
            { lock-id: lock-id }
            { beneficiary: beneficiary }
        )
        
        (ok true)
    )
)

(define-public (extend-lock (lock-id uint) (new-unlock-height uint))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (is-eq tx-sender (get owner lock-data)) ERR-NOT-AUTHORIZED)
        (asserts! (not (get claimed lock-data)) ERR-ALREADY-CLAIMED)
        (asserts! (> new-unlock-height (get unlock-height lock-data)) ERR-INVALID-UNLOCK-HEIGHT)
        
        (map-set locks
            { lock-id: lock-id }
            (merge lock-data { unlock-height: new-unlock-height })
        )
        
        (ok true)
    )
)

(define-public (set-custom-penalty (lock-id uint) (penalty-bps uint))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (is-eq tx-sender (get owner lock-data)) ERR-NOT-AUTHORIZED)
        (asserts! (<= penalty-bps u5000) ERR-PENALTY-TOO-HIGH)
        
        (map-set custom-penalties
            { lock-id: lock-id }
            { penalty-bps: penalty-bps }
        )
        
        (ok true)
    )
)

(define-public (set-early-unlock-enabled (enabled bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
        (var-set early-unlock-enabled enabled)
        (ok true)
    )
)

(define-public (set-default-penalty (penalty-bps uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (<= penalty-bps u5000) ERR-PENALTY-TOO-HIGH)
        (var-set default-penalty-bps penalty-bps)
        (ok true)
    )
)

(define-public (emergency-withdraw (lock-id uint))
    (let (
        (lock-data (unwrap! (map-get? locks { lock-id: lock-id }) ERR-LOCK-NOT-FOUND))
        (amount (get amount lock-data))
        (owner (get owner lock-data))
    )
        (asserts! (<= lock-id (var-get lock-nonce)) ERR-LOCK-NOT-FOUND)
        (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (not (get claimed lock-data)) ERR-ALREADY-CLAIMED)
        
        (try! (as-contract (stx-transfer? amount tx-sender owner)))
        
        (map-set locks
            { lock-id: lock-id }
            (merge lock-data { claimed: true })
        )
        
        (var-set total-locked (- (var-get total-locked) amount))
        
        (ok true)
    )
)

(define-private (filter-lock-id (id uint))
    (not (is-eq id (var-get lock-nonce)))
)