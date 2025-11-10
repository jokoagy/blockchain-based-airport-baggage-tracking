;; Transfer Validation Smart Contract
;; Verify luggage handovers between handling agents and flights

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-agent-not-verified (err u204))
(define-constant err-transfer-exists (err u205))

;; Data Variables
(define-data-var transfer-counter uint u0)
(define-data-var agent-counter uint u0)

;; Data Maps
(define-map transfer-records
    uint
    {
        baggage-id: uint,
        from-agent: principal,
        to-agent: principal,
        from-location: (string-ascii 100),
        to-location: (string-ascii 100),
        transfer-timestamp: uint,
        transfer-height: uint,
        verified: bool,
        flight-number: (string-ascii 20),
        transfer-type: (string-ascii 50),
        notes: (string-utf8 500),
        signature-hash: (buff 32)
    }
)

(define-map authorized-agents
    principal
    {
        agent-name: (string-ascii 100),
        agent-type: (string-ascii 50),
        airport-code: (string-ascii 10),
        authorized: bool,
        authorization-date: uint,
        total-transfers: uint
    }
)

(define-map baggage-transfer-history
    uint
    (list 50 uint)
)

(define-map agent-transfers
    principal
    (list 1000 uint)
)

(define-map flight-transfers
    (string-ascii 20)
    (list 500 uint)
)

(define-map location-transfers
    (string-ascii 100)
    (list 300 uint)
)

;; Read-only functions

(define-read-only (get-transfer-by-id (transfer-id uint))
    (map-get? transfer-records transfer-id)
)

(define-read-only (get-baggage-transfer-history (baggage-id uint))
    (default-to (list) (map-get? baggage-transfer-history baggage-id))
)

(define-read-only (get-agent-info (agent principal))
    (map-get? authorized-agents agent)
)

(define-read-only (is-agent-authorized (agent principal))
    (match (map-get? authorized-agents agent)
        agent-info (get authorized agent-info)
        false
    )
)

(define-read-only (get-agent-transfers (agent principal))
    (default-to (list) (map-get? agent-transfers agent))
)

(define-read-only (get-flight-transfers (flight-number (string-ascii 20)))
    (default-to (list) (map-get? flight-transfers flight-number))
)

(define-read-only (get-location-transfers (location (string-ascii 100)))
    (default-to (list) (map-get? location-transfers location))
)

(define-read-only (get-transfer-count)
    (var-get transfer-counter)
)

(define-read-only (get-agent-count)
    (var-get agent-counter)
)

(define-read-only (is-transfer-verified (transfer-id uint))
    (match (map-get? transfer-records transfer-id)
        transfer (get verified transfer)
        false
    )
)

;; Private functions

(define-private (add-to-baggage-history (baggage-id uint) (transfer-id uint))
    (let
        (
            (current-history (default-to (list) (map-get? baggage-transfer-history baggage-id)))
        )
        (map-set baggage-transfer-history baggage-id (unwrap-panic (as-max-len? (append current-history transfer-id) u50)))
    )
)

(define-private (add-to-agent-transfers (agent principal) (transfer-id uint))
    (let
        (
            (current-transfers (default-to (list) (map-get? agent-transfers agent)))
        )
        (map-set agent-transfers agent (unwrap-panic (as-max-len? (append current-transfers transfer-id) u1000)))
    )
)

(define-private (add-to-flight-transfers (flight-number (string-ascii 20)) (transfer-id uint))
    (let
        (
            (current-transfers (default-to (list) (map-get? flight-transfers flight-number)))
        )
        (map-set flight-transfers flight-number (unwrap-panic (as-max-len? (append current-transfers transfer-id) u500)))
    )
)

(define-private (add-to-location-transfers (location (string-ascii 100)) (transfer-id uint))
    (let
        (
            (current-transfers (default-to (list) (map-get? location-transfers location)))
        )
        (map-set location-transfers location (unwrap-panic (as-max-len? (append current-transfers transfer-id) u300)))
    )
)

(define-private (increment-agent-transfers (agent principal))
    (match (map-get? authorized-agents agent)
        agent-info (map-set authorized-agents agent
            (merge agent-info { total-transfers: (+ (get total-transfers agent-info) u1) })
        )
        false
    )
)

;; Public functions

(define-public (register-agent
    (agent principal)
    (agent-name (string-ascii 100))
    (agent-type (string-ascii 50))
    (airport-code (string-ascii 10))
)
    (begin
        ;; Only contract owner can register agents
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set authorized-agents agent
            {
                agent-name: agent-name,
                agent-type: agent-type,
                airport-code: airport-code,
                authorized: true,
                authorization-date: stacks-block-height,
                total-transfers: u0
            }
        )
        
        (var-set agent-counter (+ (var-get agent-counter) u1))
        (ok true)
    )
)

(define-public (revoke-agent-authorization (agent principal))
    (let
        (
            (agent-info (unwrap! (map-get? authorized-agents agent) err-not-found))
        )
        ;; Only contract owner can revoke authorization
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (map-set authorized-agents agent
            (merge agent-info { authorized: false })
        )
        (ok true)
    )
)

(define-public (record-transfer
    (baggage-id uint)
    (to-agent principal)
    (from-location (string-ascii 100))
    (to-location (string-ascii 100))
    (flight-number (string-ascii 20))
    (transfer-type (string-ascii 50))
    (notes (string-utf8 500))
    (signature-hash (buff 32))
)
    (let
        (
            (transfer-id (+ (var-get transfer-counter) u1))
        )
        ;; Verify both agents are authorized
        (asserts! (is-agent-authorized tx-sender) err-agent-not-verified)
        (asserts! (is-agent-authorized to-agent) err-agent-not-verified)
        
        ;; Store transfer record
        (map-set transfer-records transfer-id
            {
                baggage-id: baggage-id,
                from-agent: tx-sender,
                to-agent: to-agent,
                from-location: from-location,
                to-location: to-location,
                transfer-timestamp: stacks-block-height,
                transfer-height: stacks-block-height,
                verified: false,
                flight-number: flight-number,
                transfer-type: transfer-type,
                notes: notes,
                signature-hash: signature-hash
            }
        )
        
        ;; Add to baggage transfer history
        (add-to-baggage-history baggage-id transfer-id)
        
        ;; Add to agent transfer lists
        (add-to-agent-transfers tx-sender transfer-id)
        (add-to-agent-transfers to-agent transfer-id)
        
        ;; Add to flight transfers
        (add-to-flight-transfers flight-number transfer-id)
        
        ;; Add to location transfers
        (add-to-location-transfers from-location transfer-id)
        (add-to-location-transfers to-location transfer-id)
        
        ;; Increment agent transfer counts
        (increment-agent-transfers tx-sender)
        (increment-agent-transfers to-agent)
        
        ;; Increment counter
        (var-set transfer-counter transfer-id)
        
        (ok transfer-id)
    )
)

(define-public (verify-transfer (transfer-id uint))
    (let
        (
            (transfer (unwrap! (map-get? transfer-records transfer-id) err-not-found))
        )
        ;; Only to-agent can verify the transfer
        (asserts! (is-eq tx-sender (get to-agent transfer)) err-unauthorized)
        
        (map-set transfer-records transfer-id
            (merge transfer { verified: true })
        )
        (ok true)
    )
)

(define-public (update-transfer-notes
    (transfer-id uint)
    (new-notes (string-utf8 500))
)
    (let
        (
            (transfer (unwrap! (map-get? transfer-records transfer-id) err-not-found))
        )
        ;; Only involved agents can update notes
        (asserts! (or 
            (is-eq tx-sender (get from-agent transfer))
            (is-eq tx-sender (get to-agent transfer))
        ) err-unauthorized)
        
        (map-set transfer-records transfer-id
            (merge transfer { notes: new-notes })
        )
        (ok true)
    )
)

(define-public (batch-verify-transfers (transfer-ids (list 20 uint)))
    (let
        (
            (results (map verify-single-transfer transfer-ids))
        )
        (ok (len transfer-ids))
    )
)

(define-private (verify-single-transfer (transfer-id uint))
    (match (map-get? transfer-records transfer-id)
        transfer 
            (if (is-eq tx-sender (get to-agent transfer))
                (begin
                    (map-set transfer-records transfer-id
                        (merge transfer { verified: true })
                    )
                    true
                )
                false
            )
        false
    )
)

(define-public (get-agent-transfer-stats (agent principal))
    (ok (match (map-get? authorized-agents agent)
        agent-info (get total-transfers agent-info)
        u0
    ))
)

;; title: transfer-validation-contract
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

