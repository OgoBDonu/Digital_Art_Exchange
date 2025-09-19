;; Digital Art Exchange
;; Decentralized platform for trading digital artwork NFTs

(define-constant PLATFORM_ADMIN tx-sender)
(define-constant ERR_ACCESS_DENIED (err u400))
(define-constant ERR_ITEM_NOT_FOUND (err u401))
(define-constant ERR_DUPLICATE_LISTING (err u402))
(define-constant ERR_PAYMENT_INSUFFICIENT (err u403))
(define-constant ERR_PRICE_INVALID (err u404))
(define-constant ERR_SELF_TRANSACTION (err u405))
(define-constant ERR_OWNERSHIP_REQUIRED (err u406))
(define-constant ERR_INVALID_PARAMETERS (err u407))
(define-constant ERR_EXPIRED_OFFER (err u408))

;; Artwork listing data structure
(define-map artwork-listings uint {
    artwork-contract: principal,
    piece-id: uint,
    artist: principal,
    asking-price: uint,
    is-available: bool,
    listed-at: uint
})

;; Collector offers on artworks
(define-map collector-bids { artwork-id: uint, collector: principal } {
    bid-amount: uint,
    valid-until: uint,
    is-active: bool
})

;; Artist and collector statistics
(define-map user-metrics principal {
    pieces-sold: uint,
    total-earnings: uint,
    active-listings: uint
})

;; Platform configuration
(define-data-var commission-rate uint u300) ;; 3% in basis points
(define-data-var next-artwork-id uint u1)
(define-data-var platform-volume uint u0)

;; List artwork for sale
(define-public (list-artwork (artwork-contract <artwork-trait>) (piece-id uint) (asking-price uint))
    (let ((artwork-id (var-get next-artwork-id))
          (artist tx-sender)
          (contract-address (contract-of artwork-contract)))
        
        ;; Validate inputs
        (asserts! (> asking-price u0) ERR_PRICE_INVALID)
        (asserts! (<= asking-price u2000000000) ERR_PRICE_INVALID)
        (asserts! (<= piece-id u4294967295) ERR_INVALID_PARAMETERS)
        
        ;; Verify ownership
        (asserts! (is-some (unwrap-panic (contract-call? artwork-contract get-owner piece-id))) ERR_OWNERSHIP_REQUIRED)
        
        ;; Create listing
        (map-set artwork-listings artwork-id {
            artwork-contract: contract-address,
            piece-id: piece-id,
            artist: artist,
            asking-price: asking-price,
            is-available: true,
            listed-at: stacks-block-height
        })
        
        ;; Update artist metrics
        (let ((artist-metrics (default-to { pieces-sold: u0, total-earnings: u0, active-listings: u0 }
                                          (map-get? user-metrics artist))))
            (map-set user-metrics artist
                (merge artist-metrics { active-listings: (+ (get active-listings artist-metrics) u1) }))
        )
        
        (var-set next-artwork-id (+ artwork-id u1))
        (ok artwork-id)
    ))

;; Purchase artwork
(define-public (purchase-artwork (artwork-id uint))
    (let ((listing (unwrap! (map-get? artwork-listings artwork-id) ERR_ITEM_NOT_FOUND))
          (collector tx-sender)
          (price (get asking-price listing))
          (artist (get artist listing))
          (commission (/ (* price (var-get commission-rate)) u10000))
          (artist-payment (- price commission)))
        
        (asserts! (get is-available listing) ERR_ITEM_NOT_FOUND)
        (asserts! (not (is-eq collector artist)) ERR_SELF_TRANSACTION)
        
        ;; Process payment
        (try! (stx-transfer? artist-payment collector artist))
        (try! (stx-transfer? commission collector PLATFORM_ADMIN))
        
        ;; Update listing status
        (map-set artwork-listings artwork-id (merge listing { is-available: false }))
        
        ;; Update metrics
        (let ((artist-metrics (default-to { pieces-sold: u0, total-earnings: u0, active-listings: u0 }
                                          (map-get? user-metrics artist)))
              (collector-metrics (default-to { pieces-sold: u0, total-earnings: u0, active-listings: u0 }
                                             (map-get? user-metrics collector))))
            (map-set user-metrics artist
                (merge artist-metrics {
                    pieces-sold: (+ (get pieces-sold artist-metrics) u1),
                    total-earnings: (+ (get total-earnings artist-metrics) price),
                    active-listings: (- (get active-listings artist-metrics) u1)
                }))
            (map-set user-metrics collector
                (merge collector-metrics {
                    total-earnings: (+ (get total-earnings collector-metrics) price)
                }))
        )
        
        (var-set platform-volume (+ (var-get platform-volume) price))
        (ok true)
    ))

;; Place bid on artwork
(define-public (place-bid (artwork-id uint) (bid-amount uint) (duration uint))
    (let ((listing (unwrap! (map-get? artwork-listings artwork-id) ERR_ITEM_NOT_FOUND))
          (collector tx-sender))
        
        (asserts! (> bid-amount u0) ERR_PRICE_INVALID)
        (asserts! (<= bid-amount u2000000000) ERR_PRICE_INVALID)
        (asserts! (> duration u0) ERR_INVALID_PARAMETERS)
        (asserts! (<= duration u144000) ERR_INVALID_PARAMETERS)
        
        (let ((valid-until (+ stacks-block-height duration)))
            (asserts! (get is-available listing) ERR_ITEM_NOT_FOUND)
            (asserts! (not (is-eq collector (get artist listing))) ERR_SELF_TRANSACTION)
            
            ;; Escrow bid amount
            (try! (stx-transfer? bid-amount collector (as-contract tx-sender)))
            
            ;; Record bid
            (map-set collector-bids { artwork-id: artwork-id, collector: collector } {
                bid-amount: bid-amount,
                valid-until: valid-until,
                is-active: true
            })
            
            (ok true)
        )
    ))

;; Accept collector bid
(define-public (accept-bid (artwork-id uint) (collector principal))
    (let ((listing (unwrap! (map-get? artwork-listings artwork-id) ERR_ITEM_NOT_FOUND))
          (artist tx-sender)
          (bid-key { artwork-id: artwork-id, collector: collector }))
        
        (asserts! (> artwork-id u0) ERR_INVALID_PARAMETERS)
        (asserts! (<= artwork-id (var-get next-artwork-id)) ERR_INVALID_PARAMETERS)
        
        (let ((bid (unwrap! (map-get? collector-bids bid-key) ERR_ITEM_NOT_FOUND))
              (amount (get bid-amount bid))
              (commission (/ (* amount (var-get commission-rate)) u10000))
              (artist-payment (- amount commission)))
            
            (asserts! (is-eq artist (get artist listing)) ERR_ACCESS_DENIED)
            (asserts! (get is-available listing) ERR_ITEM_NOT_FOUND)
            (asserts! (get is-active bid) ERR_ITEM_NOT_FOUND)
            (asserts! (<= stacks-block-height (get valid-until bid)) ERR_EXPIRED_OFFER)
            
            ;; Transfer from escrow
            (try! (as-contract (stx-transfer? artist-payment tx-sender artist)))
            (try! (as-contract (stx-transfer? commission tx-sender PLATFORM_ADMIN)))
            
            ;; Update statuses
            (map-set artwork-listings artwork-id (merge listing { is-available: false }))
            (map-set collector-bids bid-key (merge bid { is-active: false }))
            
            (var-set platform-volume (+ (var-get platform-volume) amount))
            (ok true)
        )
    ))

;; Cancel artwork listing
(define-public (cancel-listing (artwork-id uint))
    (let ((listing (unwrap! (map-get? artwork-listings artwork-id) ERR_ITEM_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get artist listing)) ERR_ACCESS_DENIED)
        (asserts! (get is-available listing) ERR_ITEM_NOT_FOUND)
        
        (map-set artwork-listings artwork-id (merge listing { is-available: false }))
        (ok true)
    ))

;; Withdraw expired bid
(define-public (withdraw-bid (artwork-id uint))
    (let ((bid-key { artwork-id: artwork-id, collector: tx-sender }))
        (asserts! (> artwork-id u0) ERR_INVALID_PARAMETERS)
        (asserts! (<= artwork-id (var-get next-artwork-id)) ERR_INVALID_PARAMETERS)
        
        (let ((bid (unwrap! (map-get? collector-bids bid-key) ERR_ITEM_NOT_FOUND)))
            (asserts! (get is-active bid) ERR_ITEM_NOT_FOUND)
            (asserts! (> stacks-block-height (get valid-until bid)) ERR_ACCESS_DENIED)
            
            (try! (as-contract (stx-transfer? (get bid-amount bid) tx-sender tx-sender)))
            (map-set collector-bids bid-key (merge bid { is-active: false }))
            (ok (get bid-amount bid))
        )
    ))

;; Update commission rate (admin only)
(define-public (update-commission-rate (new-rate uint))
    (begin
        (asserts! (is-eq tx-sender PLATFORM_ADMIN) ERR_ACCESS_DENIED)
        (asserts! (<= new-rate u1000) ERR_PRICE_INVALID)
        (var-set commission-rate new-rate)
        (ok new-rate)
    ))

;; Read-only functions
(define-read-only (get-artwork-listing (artwork-id uint))
    (map-get? artwork-listings artwork-id))

(define-read-only (get-collector-bid (artwork-id uint) (collector principal))
    (map-get? collector-bids { artwork-id: artwork-id, collector: collector }))

(define-read-only (get-user-stats (user principal))
    (map-get? user-metrics user))

(define-read-only (get-commission-rate)
    (var-get commission-rate))

(define-read-only (get-platform-volume)
    (var-get platform-volume))

(define-read-only (calculate-commission (price uint))
    (let ((commission (/ (* price (var-get commission-rate)) u10000)))
        {
            commission: commission,
            artist-payment: (- price commission)
        }
    ))

;; Artwork trait definition
(define-trait artwork-trait
    (
        (get-owner (uint) (response (optional principal) uint))
        (transfer (uint principal principal) (response bool uint))
    ))
