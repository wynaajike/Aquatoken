;;; ===================================================
;;; AQUATOKEN - WATER ACCESS PAYMENT SYSTEM
;;; ===================================================
;;; A blockchain-based water access system using prepaid credits
;;; for community wells, purification systems, and water distribution.
;;; Addresses UN SDG 6: Clean Water and Sanitation through equitable access.
;;; ===================================================

;; ===================================================
;; CONSTANTS AND ERROR CODES
;; ===================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u800))
(define-constant ERR-INVALID-AMOUNT (err u801))
(define-constant ERR-INSUFFICIENT-CREDITS (err u802))
(define-constant ERR-STATION-NOT-FOUND (err u803))
(define-constant ERR-USER-NOT-FOUND (err u804))
(define-constant ERR-STATION-INACTIVE (err u805))
(define-constant ERR-INVALID-QUALITY (err u806))
(define-constant ERR-MAINTENANCE-REQUIRED (err u807))
(define-constant ERR-DAILY-LIMIT-EXCEEDED (err u808))
(define-constant ERR-INVALID-OPERATOR (err u809))
(define-constant ERR-INSUFFICIENT_BALANCE (err u810))

;; Water Source Types
(define-constant SOURCE-WELL u1)
(define-constant SOURCE-BOREHOLE u2)
(define-constant SOURCE-SPRING u3)
(define-constant SOURCE-RIVER u4)
(define-constant SOURCE-RAINWATER u5)

;; Water Quality Levels
(define-constant QUALITY-POTABLE u1)
(define-constant QUALITY-TREATED u2)
(define-constant QUALITY-RAW u3)
(define-constant QUALITY-CONTAMINATED u4)

;; Station Status
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-MAINTENANCE u2)
(define-constant STATUS-OFFLINE u3)
(define-constant STATUS-EMPTY u4)

;; Access Levels
(define-constant ACCESS-BASIC u1)
(define-constant ACCESS-PREMIUM u2)
(define-constant ACCESS-EMERGENCY u3)

;; Constants
(define-constant LITERS-PER-CREDIT u10) ;; 10 liters per credit
(define-constant DAILY-BASIC-ALLOWANCE u5) ;; 50 liters free daily
(define-constant MAINTENANCE-THRESHOLD u1000) ;; Credits before maintenance check
(define-constant BLOCKS-PER-DAY u144)

;; ===================================================
;; DATA STRUCTURES
;; ===================================================

;; Water Station Registry
(define-map water-stations
    { station-id: uint }
    {
        station-name: (string-ascii 100),
        location-coordinates: (string-ascii 50),
        operator: principal,
        water-source-type: uint,
        current-quality: uint,
        capacity-liters: uint,
        current-level-liters: uint,
        credits-per-liter: uint, ;; Cost in credits
        daily-output-liters: uint,
        total-dispensed: uint,
        station-status: uint,
        last-maintenance: uint,
        installation-date: uint,
        is-active: bool,
        community-served: (string-ascii 100)
    }
)

;; Water Users
(define-map water-users
    { user: principal }
    {
        user-name: (string-ascii 100),
        location: (string-ascii 100),
        credit-balance: uint,
        total-credits-purchased: uint,
        daily-usage-liters: uint,
        last-usage-date: uint,
        access-level: uint,
        registration-date: uint,
        household-size: uint,
        is-active: bool,
        preferred-stations: (list 5 uint),
        monthly-allowance: uint ;; For subsidized users
    }
)

;; Water Transactions
(define-map water-transactions
    { transaction-id: uint }
    {
        user: principal,
        station-id: uint,
        liters-dispensed: uint,
        credits-used: uint,
        transaction-date: uint,
        water-quality: uint,
        transaction-type: (string-ascii 20), ;; "PURCHASE", "ALLOWANCE", "EMERGENCY"
        payment-method: (string-ascii 30),
        transaction-hash: (buff 32)
    }
)

;; Station Operators
(define-map station-operators
    { operator: principal }
    {
        operator-name: (string-ascii 100),
        managed-stations: (list 10 uint),
        total-revenue: uint,
        maintenance-calls: uint,
        service-rating: uint, ;; 0-500 (5.0 scale * 100)
        registration-date: uint,
        contact-info: (string-ascii 150),
        is-active: bool,
        stake-amount: uint
    }
)

;; Water Quality Tests
(define-map quality-tests
    { test-id: uint }
    {
        station-id: uint,
        tester: principal,
        test-date: uint,
        ph-level: uint, ;; pH * 100
        tds-level: uint, ;; Total Dissolved Solids ppm
        bacteria-count: uint,
        chlorine-level: uint, ;; mg/L * 100
        quality-rating: uint, ;; 1-4 scale
        is-safe: bool,
        test-method: (string-ascii 50),
        recommendations: (optional (string-ascii 300))
    }
)

;; Maintenance Records
(define-map maintenance-records
    { maintenance-id: uint }
    {
        station-id: uint,
        technician: principal,
        maintenance-date: uint,
        maintenance-type: (string-ascii 100),
        parts-replaced: (list 5 (string-ascii 50)),
        cost: uint,
        duration-hours: uint,
        issues-found: (string-ascii 300),
        next-maintenance-due: uint,
        is-completed: bool
    }
)

;; Community Water Funds
(define-map community-funds
    { fund-id: uint }
    {
        fund-name: (string-ascii 100),
        target-community: (string-ascii 100),
        fund-balance: uint,
        contributions-received: uint,
        beneficiaries-count: uint,
        fund-purpose: (string-ascii 200),
        is-active: bool,
        creation-date: uint,
        target-amount: uint
    }
)

;; ===================================================
;; DATA VARIABLES
;; ===================================================

(define-data-var next-station-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var next-test-id uint u1)
(define-data-var next-maintenance-id uint u1)
(define-data-var next-fund-id uint u1)
(define-data-var total-users uint u0)
(define-data-var total-liters-dispensed uint u0)
(define-data-var platform-revenue uint u0)
(define-data-var credit-to-stx-rate uint u10000) ;; 1 credit = 0.01 STX

;; ===================================================
;; PRIVATE FUNCTIONS
;; ===================================================

;; Validate water source type
(define-private (is-valid-source-type (source-type uint))
    (or (is-eq source-type SOURCE-WELL)
        (or (is-eq source-type SOURCE-BOREHOLE)
            (or (is-eq source-type SOURCE-SPRING)
                (or (is-eq source-type SOURCE-RIVER)
                    (is-eq source-type SOURCE-RAINWATER)))))
)

;; Calculate daily allowance based on household size
(define-private (calculate-daily-allowance (household-size uint) (access-level uint))
    (let (
        (base-allowance (* household-size u20)) ;; 20L per person
        (level-multiplier (if (is-eq access-level ACCESS-PREMIUM) u150
                         (if (is-eq access-level ACCESS-BASIC) u100 u200)))
    )
        (/ (* base-allowance level-multiplier) u100)
    )
)

;; Check if user has daily allowance available
(define-private (has-daily-allowance (user principal))
    (match (map-get? water-users { user: user })
        user-data
            (let (
                (last-usage (get last-usage-date user-data))
                (current-day (/ stacks-block-height BLOCKS-PER-DAY))
                (last-usage-day (/ last-usage BLOCKS-PER-DAY))
                (daily-allowance (calculate-daily-allowance (get household-size user-data) (get access-level user-data)))
                (today-usage (if (is-eq current-day last-usage-day) (get daily-usage-liters user-data) u0))
            )
                (< today-usage daily-allowance)
            )
        false
    )
)

;; Calculate water cost in credits
(define-private (calculate-water-cost (station-id uint) (liters uint) (user principal))
    (match (map-get? water-stations { station-id: station-id })
        station-data
            (let (
                (cost-per-liter (get credits-per-liter station-data))
                (has-allowance (has-daily-allowance user))
                (user-data (unwrap! (map-get? water-users { user: user }) u0))
                (daily-allowance (calculate-daily-allowance (get household-size user-data) (get access-level user-data)))
                (today-usage (get daily-usage-liters user-data))
                (free-liters (if has-allowance (- daily-allowance today-usage) u0))
                (chargeable-liters (if (> liters free-liters) (- liters free-liters) u0))
            )
                (* chargeable-liters cost-per-liter)
            )
        u0
    )
)

;; Generate transaction hash
(define-private (generate-transaction-hash (user principal) (station-id uint) (liters uint))
    (keccak256 (concat (concat (unwrap-panic (to-consensus-buff? user))
                               (unwrap-panic (to-consensus-buff? station-id)))
                       (unwrap-panic (to-consensus-buff? liters))))
)

;; ===================================================
;; PUBLIC FUNCTIONS - USER MANAGEMENT
;; ===================================================

;; Register as water user
(define-public (register-user
    (user-name (string-ascii 100))
    (location (string-ascii 100))
    (household-size uint)
    (access-level uint))
    
    (let (
        (registration-date stacks-block-height)
        (monthly-allowance (calculate-daily-allowance household-size access-level))
    )
    
    (asserts! (is-none (map-get? water-users { user: tx-sender })) ERR-USER-NOT-FOUND)
    (asserts! (> household-size u0) ERR-INVALID-AMOUNT)
    (asserts! (or (is-eq access-level ACCESS-BASIC)
                  (or (is-eq access-level ACCESS-PREMIUM)
                      (is-eq access-level ACCESS-EMERGENCY))) ERR-INVALID-AMOUNT)
    
    ;; Register user
    (map-set water-users
        { user: tx-sender }
        {
            user-name: user-name,
            location: location,
            credit-balance: u0,
            total-credits-purchased: u0,
            daily-usage-liters: u0,
            last-usage-date: u0,
            access-level: access-level,
            registration-date: registration-date,
            household-size: household-size,
            is-active: true,
            preferred-stations: (list),
            monthly-allowance: monthly-allowance
        }
    )
    
    (var-set total-users (+ (var-get total-users) u1))
    (ok true)
    )
)

;; Purchase water credits
(define-public (purchase-credits (credits-amount uint))
    (let (
        (user-data (unwrap! (map-get? water-users { user: tx-sender }) ERR-USER-NOT-FOUND))
        (stx-cost (* credits-amount (var-get credit-to-stx-rate)))
    )
    
    (asserts! (get is-active user-data) ERR-USER-NOT-FOUND)
    (asserts! (> credits-amount u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? stx-cost tx-sender (as-contract tx-sender)))
    
    ;; Add credits to user balance
    (map-set water-users
        { user: tx-sender }
        (merge user-data {
            credit-balance: (+ (get credit-balance user-data) credits-amount),
            total-credits-purchased: (+ (get total-credits-purchased user-data) credits-amount)
        })
    )
    
    (var-set platform-revenue (+ (var-get platform-revenue) stx-cost))
    (ok credits-amount)
    )
)

;; ===================================================
;; PUBLIC FUNCTIONS - WATER DISPENSING
;; ===================================================

;; Dispense water from station
(define-public (dispense-water (station-id uint) (liters-requested uint))
    (let (
        (station-data (unwrap! (map-get? water-stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
        (user-data (unwrap! (map-get? water-users { user: tx-sender }) ERR-USER-NOT-FOUND))
        (credits-required (calculate-water-cost station-id liters-requested tx-sender))
        (transaction-id (var-get next-transaction-id))
        (tx-hash (generate-transaction-hash tx-sender station-id liters-requested))
        (current-day (/ stacks-block-height BLOCKS-PER-DAY))
        (last-usage-day (/ (get last-usage-date user-data) BLOCKS-PER-DAY))
        (is-same-day (is-eq current-day last-usage-day))
        (current-daily-usage (if is-same-day (get daily-usage-liters user-data) u0))
    )
    
    (asserts! (get is-active station-data) ERR-STATION-INACTIVE)
    (asserts! (is-eq (get station-status station-data) STATUS-ACTIVE) ERR-STATION-INACTIVE)
    (asserts! (>= (get current-level-liters station-data) liters-requested) ERR-INSUFFICIENT-CREDITS)
    (asserts! (>= (get credit-balance user-data) credits-required) ERR-INSUFFICIENT-CREDITS)
    (asserts! (> liters-requested u0) ERR-INVALID-AMOUNT)
    
    ;; Check daily limits for basic users
    (if (is-eq (get access-level user-data) ACCESS-BASIC)
        (asserts! (<= (+ current-daily-usage liters-requested) u200) ERR-DAILY-LIMIT-EXCEEDED) ;; 200L daily max
        true
    )
    
    ;; Update user balance and usage
    (map-set water-users
        { user: tx-sender }
        (merge user-data {
            credit-balance: (- (get credit-balance user-data) credits-required),
            daily-usage-liters: (+ current-daily-usage liters-requested),
            last-usage-date: stacks-block-height
        })
    )
    
    ;; Update station levels
    (map-set water-stations
        { station-id: station-id }
        (merge station-data {
            current-level-liters: (- (get current-level-liters station-data) liters-requested),
            total-dispensed: (+ (get total-dispensed station-data) liters-requested)
        })
    )
    
    ;; Record transaction
    (map-set water-transactions
        { transaction-id: transaction-id }
        {
            user: tx-sender,
            station-id: station-id,
            liters-dispensed: liters-requested,
            credits-used: credits-required,
            transaction-date: stacks-block-height,
            water-quality: (get current-quality station-data),
            transaction-type: (if (is-eq credits-required u0) "ALLOWANCE" "PURCHASE"),
            payment-method: "CREDITS",
            transaction-hash: tx-hash
        }
    )
    
    (var-set next-transaction-id (+ transaction-id u1))
    (var-set total-liters-dispensed (+ (var-get total-liters-dispensed) liters-requested))
    
    (ok liters-requested)
    )
)

;; ===================================================
;; PUBLIC FUNCTIONS - STATION MANAGEMENT
;; ===================================================

;; Register water station
(define-public (register-station
    (station-name (string-ascii 100))
    (location-coordinates (string-ascii 50))
    (water-source-type uint)
    (capacity-liters uint)
    (credits-per-liter uint)
    (community-served (string-ascii 100)))
    
    (let (
        (station-id (var-get next-station-id))
        (installation-date stacks-block-height)
    )
    
    (asserts! (is-valid-source-type water-source-type) ERR-INVALID-AMOUNT)
    (asserts! (> capacity-liters u0) ERR-INVALID-AMOUNT)
    (asserts! (> credits-per-liter u0) ERR-INVALID-AMOUNT)
    
    ;; Register station
    (map-set water-stations
        { station-id: station-id }
        {
            station-name: station-name,
            location-coordinates: location-coordinates,
            operator: tx-sender,
            water-source-type: water-source-type,
            current-quality: QUALITY-RAW, ;; Requires testing
            capacity-liters: capacity-liters,
            current-level-liters: capacity-liters,
            credits-per-liter: credits-per-liter,
            daily-output-liters: u0,
            total-dispensed: u0,
            station-status: STATUS-OFFLINE, ;; Requires activation
            last-maintenance: installation-date,
            installation-date: installation-date,
            is-active: false,
            community-served: community-served
        }
    )
    
    ;; Register operator if not exists
    (if (is-none (map-get? station-operators { operator: tx-sender }))
        (map-set station-operators
            { operator: tx-sender }
            {
                operator-name: "New Operator",
                managed-stations: (list station-id),
                total-revenue: u0,
                maintenance-calls: u0,
                service-rating: u300,
                registration-date: stacks-block-height,
                contact-info: "",
                is-active: true,
                stake-amount: u0
            }
        )
        (let (
            (operator-data (unwrap-panic (map-get? station-operators { operator: tx-sender })))
            (current-stations (get managed-stations operator-data))
        )
        (map-set station-operators
            { operator: tx-sender }
            (merge operator-data {
                managed-stations: (unwrap-panic (as-max-len? (append current-stations station-id) u10))
            })
        )
        )
    )
    
    (var-set next-station-id (+ station-id u1))
    (ok station-id)
    )
)

;; Refill water station
(define-public (refill-station (station-id uint) (liters-added uint))
    (let (
        (station-data (unwrap! (map-get? water-stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
    )
    
    (asserts! (is-eq tx-sender (get operator station-data)) ERR-NOT-AUTHORIZED)
    (asserts! (> liters-added u0) ERR-INVALID-AMOUNT)
    (asserts! (<= (+ (get current-level-liters station-data) liters-added) 
                  (get capacity-liters station-data)) ERR-INVALID-AMOUNT)
    
    ;; Update station level
    (map-set water-stations
        { station-id: station-id }
        (merge station-data {
            current-level-liters: (+ (get current-level-liters station-data) liters-added),
            daily-output-liters: (+ (get daily-output-liters station-data) liters-added),
            station-status: STATUS-ACTIVE
        })
    )
    
    (ok liters-added)
    )
)

;; ===================================================
;; PUBLIC FUNCTIONS - QUALITY TESTING
;; ===================================================

;; Conduct water quality test
(define-public (conduct-quality-test
    (station-id uint)
    (ph-level uint)
    (tds-level uint)
    (bacteria-count uint)
    (chlorine-level uint)
    (test-method (string-ascii 50)))
    
    (let (
        (station-data (unwrap! (map-get? water-stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
        (test-id (var-get next-test-id))
        (is-safe (and (and (>= ph-level u650) (<= ph-level u850)) ;; pH 6.5-8.5
                      (and (<= tds-level u500) ;; TDS < 500ppm
                           (<= bacteria-count u10)))) ;; Low bacteria
        (quality-rating (if is-safe 
                          (if (and (>= ph-level u700) (<= ph-level u750)) QUALITY-POTABLE QUALITY-TREATED)
                          (if (> bacteria-count u100) QUALITY-CONTAMINATED QUALITY-RAW)))
    )
    
    ;; Record test
    (map-set quality-tests
        { test-id: test-id }
        {
            station-id: station-id,
            tester: tx-sender,
            test-date: stacks-block-height,
            ph-level: ph-level,
            tds-level: tds-level,
            bacteria-count: bacteria-count,
            chlorine-level: chlorine-level,
            quality-rating: quality-rating,
            is-safe: is-safe,
            test-method: test-method,
            recommendations: none
        }
    )
    
    ;; Update station quality
    (map-set water-stations
        { station-id: station-id }
        (merge station-data {
            current-quality: quality-rating,
            station-status: (if is-safe STATUS-ACTIVE STATUS-MAINTENANCE)
        })
    )
    
    (var-set next-test-id (+ test-id u1))
    (ok quality-rating)
    )
)

;; ===================================================
;; READ-ONLY FUNCTIONS
;; ===================================================

;; Get user information
(define-read-only (get-user-info (user principal))
    (map-get? water-users { user: user })
)

;; Get station information
(define-read-only (get-station-info (station-id uint))
    (map-get? water-stations { station-id: station-id })
)

;; Get transaction information
(define-read-only (get-transaction-info (transaction-id uint))
    (map-get? water-transactions { transaction-id: transaction-id })
)

;; Calculate water cost for user
(define-read-only (calculate-cost (station-id uint) (liters uint) (user principal))
    (calculate-water-cost station-id liters user)
)

;; Check user daily allowance
(define-read-only (check-daily-allowance (user principal))
    (match (map-get? water-users { user: user })
        user-data
            (let (
                (daily-allowance (calculate-daily-allowance (get household-size user-data) (get access-level user-data)))
                (current-day (/ stacks-block-height BLOCKS-PER-DAY))
                (last-usage-day (/ (get last-usage-date user-data) BLOCKS-PER-DAY))
                (today-usage (if (is-eq current-day last-usage-day) (get daily-usage-liters user-data) u0))
            )
                {
                    daily-allowance: daily-allowance,
                    used-today: today-usage,
                    remaining: (if (> daily-allowance today-usage) (- daily-allowance today-usage) u0)
                }
            )
        {
            daily-allowance: u0,
            used-today: u0,
            remaining: u0
        }
    )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
    {
        total-users: (var-get total-users),
        total-stations: (var-get next-station-id),
        total-transactions: (var-get next-transaction-id),
        total-liters-dispensed: (var-get total-liters-dispensed),
        platform-revenue: (var-get platform-revenue)
    }
)

;; ===================================================
;; ADMIN FUNCTIONS
;; ===================================================

;; Update credit exchange rate
(define-public (update-exchange-rate (new-rate uint))
    (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> new-rate u0) ERR-INVALID-AMOUNT)
    (var-set credit-to-stx-rate new-rate)
    (ok new-rate)
    )
)

;; Activate water station
(define-public (activate-station (station-id uint))
    (let (
        (station-data (unwrap! (map-get? water-stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
    )
    
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (>= (get current-quality station-data) QUALITY-TREATED) ERR-INVALID-QUALITY)
    
    (map-set water-stations
        { station-id: station-id }
        (merge station-data {
            is-active: true,
            station-status: STATUS-ACTIVE
        })
    )
    
    (ok true)
    )
)