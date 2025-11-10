;; Baggage Registry Smart Contract
;; Register luggage with ownership and flight details

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-status (err u105))

;; Data Variables
(define-data-var baggage-counter uint u0)

;; Data Maps
(define-map baggage-records
    uint
    {
        bag-tag: (string-ascii 20),
        passenger: principal,
        passenger-name: (string-ascii 100),
        flight-number: (string-ascii 20),
        origin: (string-ascii 10),
        destination: (string-ascii 10),
        weight: uint,
        dimensions: (string-ascii 30),
        special-handling: (string-ascii 100),
        status: (string-ascii 20),
        current-location: (string-ascii 100),
        registration-height: uint,
        registration-timestamp: uint,
        last-update: uint,
        priority: (string-ascii 20)
    }
)

(define-map passenger-baggage
    principal
    (list 50 uint)
)

(define-map bag-tag-lookup
    (string-ascii 20)
    uint
)

(define-map flight-baggage
    (string-ascii 20)
    (list 500 uint)
)

(define-map location-baggage
    (string-ascii 100)
    (list 200 uint)
)

;; Read-only functions

(define-read-only (get-baggage-by-id (baggage-id uint))
    (map-get? baggage-records baggage-id)
)

(define-read-only (get-baggage-by-tag (bag-tag (string-ascii 20)))
    (match (map-get? bag-tag-lookup bag-tag)
        baggage-id (map-get? baggage-records baggage-id)
        none
    )
)

(define-read-only (get-passenger-baggage (passenger principal))
    (default-to (list) (map-get? passenger-baggage passenger))
)

(define-read-only (get-flight-baggage (flight-number (string-ascii 20)))
    (default-to (list) (map-get? flight-baggage flight-number))
)

(define-read-only (get-location-baggage (location (string-ascii 100)))
    (default-to (list) (map-get? location-baggage location))
)

(define-read-only (get-baggage-count)
    (var-get baggage-counter)
)

(define-read-only (get-baggage-status (baggage-id uint))
    (match (map-get? baggage-records baggage-id)
        baggage (some (get status baggage))
        none
    )
)

(define-read-only (get-baggage-location (baggage-id uint))
    (match (map-get? baggage-records baggage-id)
        baggage (some (get current-location baggage))
        none
    )
)

(define-read-only (check-tag-exists (bag-tag (string-ascii 20)))
    (is-some (map-get? bag-tag-lookup bag-tag))
)

;; Private functions

(define-private (add-to-passenger-list (passenger principal) (baggage-id uint))
    (let
        (
            (current-list (default-to (list) (map-get? passenger-baggage passenger)))
        )
        (map-set passenger-baggage passenger (unwrap-panic (as-max-len? (append current-list baggage-id) u50)))
    )
)

(define-private (add-to-flight-list (flight-number (string-ascii 20)) (baggage-id uint))
    (let
        (
            (current-list (default-to (list) (map-get? flight-baggage flight-number)))
        )
        (map-set flight-baggage flight-number (unwrap-panic (as-max-len? (append current-list baggage-id) u500)))
    )
)

(define-private (add-to-location-list (location (string-ascii 100)) (baggage-id uint))
    (let
        (
            (current-list (default-to (list) (map-get? location-baggage location)))
        )
        (map-set location-baggage location (unwrap-panic (as-max-len? (append current-list baggage-id) u200)))
    )
)

;; Public functions

(define-public (register-baggage
    (bag-tag (string-ascii 20))
    (passenger principal)
    (passenger-name (string-ascii 100))
    (flight-number (string-ascii 20))
    (origin (string-ascii 10))
    (destination (string-ascii 10))
    (weight uint)
    (dimensions (string-ascii 30))
    (special-handling (string-ascii 100))
    (priority (string-ascii 20))
)
    (let
        (
            (baggage-id (+ (var-get baggage-counter) u1))
            (registration-time stacks-block-height)
        )
        ;; Check if bag tag already exists
        (asserts! (is-none (map-get? bag-tag-lookup bag-tag)) err-already-exists)
        
        ;; Validate inputs
        (asserts! (> (len bag-tag) u0) err-invalid-input)
        (asserts! (> (len flight-number) u0) err-invalid-input)
        
        ;; Store baggage record
        (map-set baggage-records baggage-id
            {
                bag-tag: bag-tag,
                passenger: passenger,
                passenger-name: passenger-name,
                flight-number: flight-number,
                origin: origin,
                destination: destination,
                weight: weight,
                dimensions: dimensions,
                special-handling: special-handling,
                status: "checked-in",
                current-location: origin,
                registration-height: stacks-block-height,
                registration-timestamp: registration-time,
                last-update: registration-time,
                priority: priority
            }
        )
        
        ;; Store bag tag lookup
        (map-set bag-tag-lookup bag-tag baggage-id)
        
        ;; Add to passenger's baggage list
        (add-to-passenger-list passenger baggage-id)
        
        ;; Add to flight baggage list
        (add-to-flight-list flight-number baggage-id)
        
        ;; Add to location list
        (add-to-location-list origin baggage-id)
        
        ;; Increment counter
        (var-set baggage-counter baggage-id)
        
        (ok baggage-id)
    )
)

(define-public (update-baggage-status
    (baggage-id uint)
    (new-status (string-ascii 20))
)
    (let
        (
            (baggage (unwrap! (map-get? baggage-records baggage-id) err-not-found))
        )
        (map-set baggage-records baggage-id
            (merge baggage { 
                status: new-status,
                last-update: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (update-baggage-location
    (baggage-id uint)
    (new-location (string-ascii 100))
)
    (let
        (
            (baggage (unwrap! (map-get? baggage-records baggage-id) err-not-found))
        )
        ;; Add to new location list
        (add-to-location-list new-location baggage-id)
        
        (map-set baggage-records baggage-id
            (merge baggage { 
                current-location: new-location,
                last-update: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (update-status-and-location
    (baggage-id uint)
    (new-status (string-ascii 20))
    (new-location (string-ascii 100))
)
    (let
        (
            (baggage (unwrap! (map-get? baggage-records baggage-id) err-not-found))
        )
        ;; Add to new location list
        (add-to-location-list new-location baggage-id)
        
        (map-set baggage-records baggage-id
            (merge baggage { 
                status: new-status,
                current-location: new-location,
                last-update: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (mark-delivered (baggage-id uint))
    (let
        (
            (baggage (unwrap! (map-get? baggage-records baggage-id) err-not-found))
        )
        (map-set baggage-records baggage-id
            (merge baggage { 
                status: "delivered",
                current-location: (get destination baggage),
                last-update: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (mark-lost (baggage-id uint))
    (let
        (
            (baggage (unwrap! (map-get? baggage-records baggage-id) err-not-found))
        )
        ;; Only contract owner can mark as lost
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set baggage-records baggage-id
            (merge baggage { 
                status: "lost",
                last-update: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-public (update-special-handling
    (baggage-id uint)
    (new-handling (string-ascii 100))
)
    (let
        (
            (baggage (unwrap! (map-get? baggage-records baggage-id) err-not-found))
        )
        (map-set baggage-records baggage-id
            (merge baggage { special-handling: new-handling })
        )
        (ok true)
    )
)

;; title: baggage-registry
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

