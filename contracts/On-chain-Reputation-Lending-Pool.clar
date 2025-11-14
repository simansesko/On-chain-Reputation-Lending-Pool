(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_LOAN_NOT_FOUND (err u103))
(define-constant ERR_LOAN_ALREADY_REPAID (err u104))
(define-constant ERR_INSUFFICIENT_CREDIT (err u105))
(define-constant ERR_OVERDUE_LOAN (err u106))
(define-constant BASE_INTEREST_RATE u5)
(define-constant REPUTATION_MULTIPLIER u10)
(define-constant MAX_CREDIT_MULTIPLIER u5)
(define-constant LOAN_DURATION_BLOCKS u1000)

(define-constant ERR_EXTENSION_LIMIT_REACHED (err u107))
(define-constant ERR_ALREADY_OVERDUE (err u108))
(define-constant EXTENSION_BLOCKS u500)
(define-constant EXTENSION_FEE_RATE u2)
(define-constant MAX_EXTENSIONS u2)

(define-data-var total-pool-balance uint u0)
(define-data-var next-loan-id uint u1)

(define-map user-reputation
    principal
    {
        score: uint,
        total-borrowed: uint,
        total-repaid: uint,
        successful-loans: uint,
        failed-loans: uint,
        last-update: uint,
    }
)

(define-map active-loans
    uint
    {
        borrower: principal,
        amount: uint,
        interest-rate: uint,
        start-block: uint,
        due-block: uint,
        repaid: bool,
        extensions-used: uint,
    }
)

(define-map user-loans
    principal
    (list 50 uint)
)

(define-read-only (get-pool-balance)
    (var-get total-pool-balance)
)

(define-read-only (get-user-reputation (user principal))
    (default-to {
        score: u0,
        total-borrowed: u0,
        total-repaid: u0,
        successful-loans: u0,
        failed-loans: u0,
        last-update: u0,
    }
        (map-get? user-reputation user)
    )
)

(define-read-only (get-loan-details (loan-id uint))
    (map-get? active-loans loan-id)
)

(define-read-only (calculate-credit-limit (user principal))
    (let (
            (reputation (get-user-reputation user))
            (base-credit (+ u1000000 (* (get total-repaid reputation) u10)))
            (score-multiplier (if (<= (+ u100 (* (get score reputation) REPUTATION_MULTIPLIER))
                    (* MAX_CREDIT_MULTIPLIER u100)
                )
                (+ u100 (* (get score reputation) REPUTATION_MULTIPLIER))
                (* MAX_CREDIT_MULTIPLIER u100)
            ))
        )
        (/ (* base-credit score-multiplier) u100)
    )
)

(define-read-only (calculate-interest-rate (user principal))
    (let (
            (reputation (get-user-reputation user))
            (score (get score reputation))
        )
        (if (> score u80)
            u3
            (if (> score u60)
                u4
                (if (> score u40)
                    BASE_INTEREST_RATE
                    (+ BASE_INTEREST_RATE u2)
                )
            )
        )
    )
)

(define-read-only (calculate-reputation-score (user principal))
    (let (
            (reputation (get-user-reputation user))
            (total-loans (+ (get successful-loans reputation) (get failed-loans reputation)))
            (success-rate (if (> total-loans u0)
                (/ (* (get successful-loans reputation) u100) total-loans)
                u100
            ))
            (repayment-ratio (if (> (get total-borrowed reputation) u0)
                (/ (* (get total-repaid reputation) u100)
                    (get total-borrowed reputation)
                )
                u100
            ))
        )
        (/ (+ success-rate repayment-ratio) u2)
    )
)

(define-public (deposit (amount uint))
    (begin
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
        (ok amount)
    )
)

(define-public (withdraw (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount (var-get total-pool-balance))
            ERR_INSUFFICIENT_BALANCE
        )
        (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
        (var-set total-pool-balance (- (var-get total-pool-balance) amount))
        (ok amount)
    )
)

(define-public (request-loan (amount uint))
    (let (
            (credit-limit (calculate-credit-limit tx-sender))
            (interest-rate (calculate-interest-rate tx-sender))
            (loan-id (var-get next-loan-id))
            (current-block stacks-block-height)
            (due-block (+ current-block LOAN_DURATION_BLOCKS))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= amount credit-limit) ERR_INSUFFICIENT_CREDIT)
        (asserts! (<= amount (var-get total-pool-balance))
            ERR_INSUFFICIENT_BALANCE
        )

        (map-set active-loans loan-id {
            borrower: tx-sender,
            amount: amount,
            interest-rate: interest-rate,
            start-block: current-block,
            due-block: due-block,
            repaid: false,
            extensions-used: u0,
        })

        (map-set user-loans tx-sender
            (unwrap!
                (as-max-len?
                    (append (default-to (list) (map-get? user-loans tx-sender))
                        loan-id
                    )
                    u50
                )
                ERR_INVALID_AMOUNT
            ))

        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        (var-set total-pool-balance (- (var-get total-pool-balance) amount))
        (var-set next-loan-id (+ loan-id u1))

        (let ((current-rep (get-user-reputation tx-sender)))
            (map-set user-reputation tx-sender
                (merge current-rep {
                    total-borrowed: (+ (get total-borrowed current-rep) amount),
                    last-update: current-block,
                })
            )
        )

        (ok loan-id)
    )
)

(define-public (repay-loan (loan-id uint))
    (let (
            (loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
            (borrower (get borrower loan))
            (principal-amount (get amount loan))
            (interest-rate (get interest-rate loan))
            (interest-amount (/ (* principal-amount interest-rate) u100))
            (total-repayment (+ principal-amount interest-amount))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender borrower) ERR_NOT_AUTHORIZED)
        (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)

        (try! (stx-transfer? total-repayment tx-sender (as-contract tx-sender)))
        (var-set total-pool-balance
            (+ (var-get total-pool-balance) total-repayment)
        )

        (map-set active-loans loan-id (merge loan { repaid: true }))

        (let (
                (current-rep (get-user-reputation borrower))
                (is-on-time (<= current-block (get due-block loan)))
            )
            (map-set user-reputation borrower
                (merge current-rep {
                    total-repaid: (+ (get total-repaid current-rep) total-repayment),
                    successful-loans: (if is-on-time
                        (+ (get successful-loans current-rep) u1)
                        (get successful-loans current-rep)
                    ),
                    failed-loans: (if is-on-time
                        (get failed-loans current-rep)
                        (+ (get failed-loans current-rep) u1)
                    ),
                    score: (calculate-reputation-score borrower),
                    last-update: current-block,
                })
            )
        )

        (ok total-repayment)
    )
)

(define-public (liquidate-loan (loan-id uint))
    (let (
            (loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
            (current-block stacks-block-height)
            (borrower (get borrower loan))
        )
        (asserts! (> current-block (get due-block loan)) ERR_INVALID_AMOUNT)
        (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)

        (map-set active-loans loan-id (merge loan { repaid: true }))

        (let ((current-rep (get-user-reputation borrower)))
            (map-set user-reputation borrower
                (merge current-rep {
                    failed-loans: (+ (get failed-loans current-rep) u1),
                    score: (if (>= (get score current-rep) u20)
                        (- (get score current-rep) u20)
                        u0
                    ),
                    last-update: current-block,
                })
            )
        )

        (ok loan-id)
    )
)


(define-map lender-deposits
    principal
    {
        amount: uint,
        share-percentage: uint,
        deposit-block: uint,
        total-yield-claimed: uint,
    }
)

(define-map lender-yields
    principal
    uint
)

(define-read-only (get-lender-info (lender principal))
    (default-to {
        amount: u0,
        share-percentage: u0,
        deposit-block: u0,
        total-yield-claimed: u0,
    }
        (map-get? lender-deposits lender)
    )
)

(define-read-only (get-lender-yield (lender principal))
    (default-to u0 (map-get? lender-yields lender))
)

(define-private (calculate-share-percentage (lender-amount uint) (total-pool uint))
    (if (is-eq total-pool u0)
        u0
        (/ (* lender-amount u10000) total-pool)
    )
)

(define-private (distribute-interest-to-lenders (interest uint))
    (ok interest)
)

(define-public (enhanced-deposit (amount uint))
    (let (
            (current-pool (var-get total-pool-balance))
            (existing-deposit (get-lender-info tx-sender))
            (new-total-amount (+ (get amount existing-deposit) amount))
            (new-pool-balance (+ current-pool amount))
        )
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        (map-set lender-deposits tx-sender {
            amount: new-total-amount,
            share-percentage: (calculate-share-percentage new-total-amount new-pool-balance),
            deposit-block: stacks-block-height,
            total-yield-claimed: (get total-yield-claimed existing-deposit),
        })
        
        (var-set total-pool-balance new-pool-balance)
        (ok amount)
    )
)

(define-public (claim-yield)
    (let (
            (yield-amount (get-lender-yield tx-sender))
            (lender-info (get-lender-info tx-sender))
        )
        (asserts! (> yield-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (<= yield-amount (var-get total-pool-balance)) ERR_INSUFFICIENT_BALANCE)
        
        (try! (as-contract (stx-transfer? yield-amount tx-sender tx-sender)))
        
        (map-set lender-yields tx-sender u0)
        (map-set lender-deposits tx-sender
            (merge lender-info {
                total-yield-claimed: (+ (get total-yield-claimed lender-info) yield-amount),
            })
        )
        
        (var-set total-pool-balance (- (var-get total-pool-balance) yield-amount))
        (ok yield-amount)
    )
)

(define-public (extend-loan (loan-id uint))
    (let (
        (loan (unwrap! (map-get? active-loans loan-id) ERR_LOAN_NOT_FOUND))
        (borrower (get borrower loan))
        (principal-amount (get amount loan))
        (current-block stacks-block-height)
        (extension-fee (/ (* principal-amount EXTENSION_FEE_RATE) u100))
        (extensions-used (get extensions-used loan))
    )

        (asserts! (is-eq tx-sender borrower) ERR_NOT_AUTHORIZED)
        (asserts! (not (get repaid loan)) ERR_LOAN_ALREADY_REPAID)
        (asserts! (<= current-block (get due-block loan)) ERR_ALREADY_OVERDUE)
        (asserts! (< (get extensions-used loan) MAX_EXTENSIONS) ERR_EXTENSION_LIMIT_REACHED)
        
        (try! (stx-transfer? extension-fee tx-sender (as-contract tx-sender)))
        (var-set total-pool-balance (+ (var-get total-pool-balance) extension-fee))
        
        (map-set active-loans loan-id (merge loan {
            due-block: (+ (get due-block loan) EXTENSION_BLOCKS),
            extensions-used: (+ extensions-used u1),
        }))
        
        (let (
                (current-rep (get-user-reputation borrower))
                (penalty-score (if (>= (get score current-rep) u5)
                    (- (get score current-rep) u5)
                    u0
                ))
            )
            (map-set user-reputation borrower (merge current-rep {
                score: penalty-score,
                last-update: current-block,
            }))
        )
        
        (ok {
            new-due-block: (+ (get due-block loan) EXTENSION_BLOCKS),
            fee-paid: extension-fee,
            extensions-remaining: (- MAX_EXTENSIONS (+ extensions-used u1)),
        })
    )
)

(define-read-only (get-extension-info (loan-id uint))
    (match (map-get? active-loans loan-id)
        loan-data (ok {
            extensions-used: (get extensions-used loan-data),
            extensions-available: (- MAX_EXTENSIONS (get extensions-used loan-data)),
            extension-fee: (/ (* (get amount loan-data) EXTENSION_FEE_RATE) u100),
            blocks-per-extension: EXTENSION_BLOCKS,
        })
        ERR_LOAN_NOT_FOUND
    )
)