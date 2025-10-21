;; Farm Coordination Smart Contract
;; Manages seasonal planning, harvest sharing, CSA memberships, and farm visits

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_INSUFFICIENT_FUNDS (err u402))
(define-constant ERR_EXPIRED (err u410))
(define-constant ERR_FULL_CAPACITY (err u413))

;; Data Variables
(define-data-var next-member-id uint u1)
(define-data-var next-harvest-id uint u1)
(define-data-var next-visit-id uint u1)
(define-data-var membership-fee uint u1000000) ;; 1 STX in micro-STX
(define-data-var platform-revenue uint u0)

;; Data Maps
(define-map Members uint {
    owner: principal,
    name: (string-utf8 100),
    email: (string-utf8 100),
    phone: (string-utf8 20),
    address: (string-utf8 200),
    membership-type: (string-utf8 20),
    start-date: uint,
    end-date: uint,
    payment-status: bool,
    dietary-preferences: (list 10 (string-utf8 50)),
    active: bool
})

(define-map Harvests uint {
    farm-address: principal,
    crop-type: (string-utf8 50),
    quantity: uint,
    harvest-date: uint,
    distribution-date: uint,
    price-per-share: uint,
    available-shares: uint,
    total-shares: uint,
    quality-grade: (string-utf8 20),
    organic-certified: bool,
    description: (string-utf8 500)
})

(define-map HarvestDistribution { harvest-id: uint, member-id: uint } {
    quantity-allocated: uint,
    pickup-status: bool,
    pickup-date: (optional uint),
    feedback-rating: (optional uint),
    feedback-notes: (optional (string-utf8 200))
})

(define-map FarmVisits uint {
    farm-address: principal,
    visit-date: uint,
    visit-time: (string-utf8 20),
    max-visitors: uint,
    current-visitors: uint,
    visit-type: (string-utf8 50),
    cost: uint,
    description: (string-utf8 300),
    requirements: (optional (string-utf8 200)),
    active: bool
})

(define-map VisitRegistrations { visit-id: uint, member-id: uint } {
    registration-date: uint,
    number-of-guests: uint,
    special-requests: (optional (string-utf8 200)),
    payment-status: bool,
    attendance-confirmed: bool
})

(define-map SeasonalPlans uint {
    farm-address: principal,
    season: (string-utf8 20),
    year: uint,
    planned-crops: (list 20 (string-utf8 50)),
    expected-harvest-dates: (list 20 uint),
    estimated-yields: (list 20 uint),
    member-preferences-considered: bool,
    sustainability-practices: (list 10 (string-utf8 100)),
    approved: bool
})

(define-map MemberPreferences uint {
    preferred-vegetables: (list 10 (string-utf8 50)),
    preferred-fruits: (list 10 (string-utf8 50)),
    allergies: (list 5 (string-utf8 50)),
    quantity-preference: (string-utf8 20),
    delivery-preference: (string-utf8 20),
    dietary-restrictions: (list 5 (string-utf8 50))
})

;; Authorization Functions
(define-private (is-contract-owner (sender principal))
    (is-eq sender CONTRACT_OWNER)
)

(define-private (is-member-owner (member-id uint) (sender principal))
    (match (map-get? Members member-id)
        member (is-eq (get owner member) sender)
        false
    )
)

;; Member Management Functions
(define-public (register-member 
    (name (string-utf8 100))
    (email (string-utf8 100))
    (phone (string-utf8 20))
    (address (string-utf8 200))
    (membership-type (string-utf8 20))
    (dietary-preferences (list 10 (string-utf8 50)))
)
    (let (
        (member-id (var-get next-member-id))
        (membership-duration u31536000) ;; 1 year in seconds
        (current-time u1000000) ;; Mock timestamp
    )
        (asserts! (> (len name) u0) ERR_INVALID_INPUT)
        (asserts! (> (len email) u0) ERR_INVALID_INPUT)
        (try! (stx-transfer? (var-get membership-fee) tx-sender (as-contract tx-sender)))
        
        (map-set Members member-id {
            owner: tx-sender,
            name: name,
            email: email,
            phone: phone,
            address: address,
            membership-type: membership-type,
            start-date: current-time,
            end-date: (+ current-time membership-duration),
            payment-status: true,
            dietary-preferences: dietary-preferences,
            active: true
        })
        
        (var-set platform-revenue (+ (var-get platform-revenue) (var-get membership-fee)))
        (var-set next-member-id (+ member-id u1))
        (ok member-id)
    )
)

(define-public (update-member-preferences 
    (member-id uint)
    (preferred-vegetables (list 10 (string-utf8 50)))
    (preferred-fruits (list 10 (string-utf8 50)))
    (allergies (list 5 (string-utf8 50)))
    (quantity-preference (string-utf8 20))
    (delivery-preference (string-utf8 20))
    (dietary-restrictions (list 5 (string-utf8 50)))
)
    (asserts! (is-member-owner member-id tx-sender) ERR_UNAUTHORIZED)
    
    (map-set MemberPreferences member-id {
        preferred-vegetables: preferred-vegetables,
        preferred-fruits: preferred-fruits,
        allergies: allergies,
        quantity-preference: quantity-preference,
        delivery-preference: delivery-preference,
        dietary-restrictions: dietary-restrictions
    })
    (ok true)
)

(define-public (renew-membership (member-id uint))
    (let (
        (member (unwrap! (map-get? Members member-id) ERR_NOT_FOUND))
        (membership-duration u31536000) ;; 1 year in seconds
        (current-time u1000000) ;; Mock timestamp
    )
        (asserts! (is-member-owner member-id tx-sender) ERR_UNAUTHORIZED)
        (try! (stx-transfer? (var-get membership-fee) tx-sender (as-contract tx-sender)))
        
        (map-set Members member-id (merge member {
            end-date: (+ current-time membership-duration),
            payment-status: true,
            active: true
        }))
        
        (var-set platform-revenue (+ (var-get platform-revenue) (var-get membership-fee)))
        (ok true)
    )
)

;; Harvest Management Functions
(define-public (create-harvest 
    (crop-type (string-utf8 50))
    (quantity uint)
    (harvest-date uint)
    (distribution-date uint)
    (price-per-share uint)
    (total-shares uint)
    (quality-grade (string-utf8 20))
    (organic-certified bool)
    (description (string-utf8 500))
)
    (let (
        (harvest-id (var-get next-harvest-id))
    )
        (asserts! (> quantity u0) ERR_INVALID_INPUT)
        (asserts! (> total-shares u0) ERR_INVALID_INPUT)
        (asserts! (> harvest-date u0) ERR_INVALID_INPUT)
        
        (map-set Harvests harvest-id {
            farm-address: tx-sender,
            crop-type: crop-type,
            quantity: quantity,
            harvest-date: harvest-date,
            distribution-date: distribution-date,
            price-per-share: price-per-share,
            available-shares: total-shares,
            total-shares: total-shares,
            quality-grade: quality-grade,
            organic-certified: organic-certified,
            description: description
        })
        
        (var-set next-harvest-id (+ harvest-id u1))
        (ok harvest-id)
    )
)

(define-public (allocate-harvest 
    (harvest-id uint)
    (member-id uint)
    (quantity-requested uint)
)
    (let (
        (harvest (unwrap! (map-get? Harvests harvest-id) ERR_NOT_FOUND))
        (member (unwrap! (map-get? Members member-id) ERR_NOT_FOUND))
        (current-time u1000000) ;; Mock timestamp
    )
        (asserts! (get active member) ERR_UNAUTHORIZED)
        (asserts! (>= (get end-date member) current-time) ERR_EXPIRED)
        (asserts! (>= (get available-shares harvest) quantity-requested) ERR_INSUFFICIENT_FUNDS)
        
        ;; Transfer payment for harvest share
        (try! (stx-transfer? (* quantity-requested (get price-per-share harvest)) tx-sender (get farm-address harvest)))
        
        (map-set HarvestDistribution { harvest-id: harvest-id, member-id: member-id } {
            quantity-allocated: quantity-requested,
            pickup-status: false,
            pickup-date: none,
            feedback-rating: none,
            feedback-notes: none
        })
        
        (map-set Harvests harvest-id (merge harvest {
            available-shares: (- (get available-shares harvest) quantity-requested)
        }))
        
        (ok true)
    )
)

(define-public (confirm-harvest-pickup 
    (harvest-id uint)
    (member-id uint)
    (rating uint)
    (feedback-notes (string-utf8 200))
)
    (let (
        (distribution (unwrap! (map-get? HarvestDistribution { harvest-id: harvest-id, member-id: member-id }) ERR_NOT_FOUND))
        (current-time u1000000) ;; Mock timestamp
    )
        (asserts! (is-member-owner member-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (<= rating u5) ERR_INVALID_INPUT)
        
        (map-set HarvestDistribution { harvest-id: harvest-id, member-id: member-id } (merge distribution {
            pickup-status: true,
            pickup-date: (some current-time),
            feedback-rating: (some rating),
            feedback-notes: (some feedback-notes)
        }))
        
        (ok true)
    )
)

;; Farm Visit Management Functions
(define-public (create-farm-visit 
    (visit-date uint)
    (visit-time (string-utf8 20))
    (max-visitors uint)
    (visit-type (string-utf8 50))
    (cost uint)
    (description (string-utf8 300))
    (requirements (optional (string-utf8 200)))
)
    (let (
        (visit-id (var-get next-visit-id))
        (current-time u1000000) ;; Mock timestamp
    )
        (asserts! (> visit-date current-time) ERR_INVALID_INPUT)
        (asserts! (> max-visitors u0) ERR_INVALID_INPUT)
        
        (map-set FarmVisits visit-id {
            farm-address: tx-sender,
            visit-date: visit-date,
            visit-time: visit-time,
            max-visitors: max-visitors,
            current-visitors: u0,
            visit-type: visit-type,
            cost: cost,
            description: description,
            requirements: requirements,
            active: true
        })
        
        (var-set next-visit-id (+ visit-id u1))
        (ok visit-id)
    )
)

(define-public (register-for-visit 
    (visit-id uint)
    (member-id uint)
    (number-of-guests uint)
    (special-requests (optional (string-utf8 200)))
)
    (let (
        (visit (unwrap! (map-get? FarmVisits visit-id) ERR_NOT_FOUND))
        (member (unwrap! (map-get? Members member-id) ERR_NOT_FOUND))
        (current-time u1000000) ;; Mock timestamp
        (total-attendees (+ u1 number-of-guests))
        (total-cost (* total-attendees (get cost visit)))
    )
        (asserts! (is-member-owner member-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (get active member) ERR_UNAUTHORIZED)
        (asserts! (get active visit) ERR_NOT_FOUND)
        (asserts! (<= (+ (get current-visitors visit) total-attendees) (get max-visitors visit)) ERR_FULL_CAPACITY)
        (asserts! (> (get visit-date visit) current-time) ERR_EXPIRED)
        
        ;; Transfer payment for visit
        (try! (stx-transfer? total-cost tx-sender (get farm-address visit)))
        
        (map-set VisitRegistrations { visit-id: visit-id, member-id: member-id } {
            registration-date: current-time,
            number-of-guests: number-of-guests,
            special-requests: special-requests,
            payment-status: true,
            attendance-confirmed: false
        })
        
        (map-set FarmVisits visit-id (merge visit {
            current-visitors: (+ (get current-visitors visit) total-attendees)
        }))
        
        (ok true)
    )
)

;; Seasonal Planning Functions
(define-public (create-seasonal-plan 
    (season (string-utf8 20))
    (year uint)
    (planned-crops (list 20 (string-utf8 50)))
    (expected-harvest-dates (list 20 uint))
    (estimated-yields (list 20 uint))
    (sustainability-practices (list 10 (string-utf8 100)))
)
    (let (
        (plan-id (var-get next-harvest-id)) ;; Reusing ID counter
        (current-year u2024) ;; Current year constant
    )
        (asserts! (>= year (+ current-year u2020)) ERR_INVALID_INPUT) ;; Adjusting for blockchain time
        (asserts! (> (len planned-crops) u0) ERR_INVALID_INPUT)
        
        (map-set SeasonalPlans plan-id {
            farm-address: tx-sender,
            season: season,
            year: year,
            planned-crops: planned-crops,
            expected-harvest-dates: expected-harvest-dates,
            estimated-yields: estimated-yields,
            member-preferences-considered: true,
            sustainability-practices: sustainability-practices,
            approved: false
        })
        
        (ok plan-id)
    )
)

;; Read-Only Functions
(define-read-only (get-member (member-id uint))
    (map-get? Members member-id)
)

(define-read-only (get-harvest (harvest-id uint))
    (map-get? Harvests harvest-id)
)

(define-read-only (get-visit (visit-id uint))
    (map-get? FarmVisits visit-id)
)

(define-read-only (get-member-preferences (member-id uint))
    (map-get? MemberPreferences member-id)
)

(define-read-only (get-harvest-distribution (harvest-id uint) (member-id uint))
    (map-get? HarvestDistribution { harvest-id: harvest-id, member-id: member-id })
)

(define-read-only (get-platform-stats)
    {
        total-members: (- (var-get next-member-id) u1),
        total-harvests: (- (var-get next-harvest-id) u1),
        total-visits: (- (var-get next-visit-id) u1),
        platform-revenue: (var-get platform-revenue),
        membership-fee: (var-get membership-fee)
    }
)

;; title: farm-coordination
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

