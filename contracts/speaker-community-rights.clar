;; Speaker Community Rights
;; Cultural ownership and teaching authorization management

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-INVALID-PARAMS (err u203))
(define-constant ERR-ACCESS-DENIED (err u204))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u205))
(define-constant ERR-TEACHING-NOT-AUTHORIZED (err u206))

;; Data Variables
(define-data-var next-community-id uint u1)
(define-data-var next-authorization-id uint u1)
(define-data-var next-dispute-id uint u1)
(define-data-var contract-admin principal CONTRACT-OWNER)

;; Data Maps
(define-map language-communities
  uint ;; community-id
  {
    language-name: (string-ascii 100),
    community-name: (string-ascii 100),
    description: (string-utf8 500),
    founder: principal,
    creation-block: uint,
    member-count: uint,
    governance-type: (string-ascii 30), ;; "elder-council", "consensus", "delegate"
    active: bool
  }
)

(define-map community-members
  { community-id: uint, member: principal }
  {
    member-type: (string-ascii 30), ;; "elder", "fluent-speaker", "learner", "cultural-keeper"
    join-block: uint,
    contribution-score: uint,
    teaching-authorized: bool,
    voting-power: uint,
    active: bool
  }
)

(define-map teaching-authorizations
  uint ;; authorization-id
  {
    community-id: uint,
    teacher: principal,
    authorization-level: (string-ascii 20), ;; "basic", "intermediate", "advanced", "ceremonial"
    subject-areas: (string-ascii 200),
    restrictions: (string-utf8 300),
    authorized-by: principal,
    authorization-block: uint,
    expiry-block: (optional uint),
    active: bool
  }
)

(define-map learning-access
  { community-id: uint, learner: principal }
  {
    access-level: (string-ascii 20), ;; "observer", "basic-learner", "advanced-learner"
    granted-by: principal,
    granted-block: uint,
    expiry-block: (optional uint),
    cultural-protocols-agreed: bool,
    payment-required: bool,
    payment-amount: uint
  }
)

(define-map cultural-protocols
  uint ;; community-id
  {
    protocol-document: (string-ascii 500),
    sacred-content-restrictions: (string-ascii 300),
    teaching-guidelines: (string-ascii 400),
    attribution-requirements: (string-ascii 200),
    commercial-use-policy: (string-ascii 100),
    last-updated-block: uint
  }
)

(define-map revenue-sharing
  { community-id: uint, participant: principal }
  {
    role: (string-ascii 30), ;; "teacher", "elder", "contributor", "community"
    share-percentage: uint,
    total-earned: uint,
    last-payment-block: uint
  }
)

(define-map disputes
  uint ;; dispute-id
  {
    community-id: uint,
    plaintiff: principal,
    defendant: principal,
    dispute-type: (string-ascii 40), ;; "unauthorized-teaching", "cultural-appropriation", "protocol-violation"
    description: (string-utf8 1000),
    evidence: (optional (string-ascii 300)),
    filed-block: uint,
    status: (string-ascii 20), ;; "open", "mediation", "resolved", "dismissed"
    mediator: (optional principal),
    resolution: (optional (string-utf8 500)),
    resolution-block: (optional uint)
  }
)

(define-map authorized-mediators principal bool)

;; Private Functions
(define-private (is-contract-admin (user principal))
  (is-eq user (var-get contract-admin))
)

(define-private (is-authorized-mediator (user principal))
  (or
    (is-contract-admin user)
    (default-to false (map-get? authorized-mediators user))
  )
)

(define-private (is-community-member (community-id uint) (user principal))
  (is-some (map-get? community-members { community-id: community-id, member: user }))
)

(define-private (is-community-elder (community-id uint) (user principal))
  (match (map-get? community-members { community-id: community-id, member: user })
    member-info (is-eq (get member-type member-info) "elder")
    false
  )
)

(define-private (has-teaching-authority (community-id uint) (user principal))
  (match (map-get? community-members { community-id: community-id, member: user })
    member-info (get teaching-authorized member-info)
    false
  )
)

(define-private (increment-community-id)
  (let ((current-id (var-get next-community-id)))
    (var-set next-community-id (+ current-id u1))
    current-id
  )
)

(define-private (increment-authorization-id)
  (let ((current-id (var-get next-authorization-id)))
    (var-set next-authorization-id (+ current-id u1))
    current-id
  )
)

(define-private (increment-dispute-id)
  (let ((current-id (var-get next-dispute-id)))
    (var-set next-dispute-id (+ current-id u1))
    current-id
  )
)

;; Public Functions

;; Create language community
(define-public (create-community
  (language-name (string-ascii 100))
  (community-name (string-ascii 100))
  (description (string-utf8 500))
  (governance-type (string-ascii 30))
)
  (let
    (
      (community-id (increment-community-id))
    )
    (asserts! (> (len language-name) u0) ERR-INVALID-PARAMS)
    (asserts! (> (len community-name) u0) ERR-INVALID-PARAMS)
    (asserts! (> (len description) u10) ERR-INVALID-PARAMS)
    
    ;; Create community
    (map-set language-communities community-id {
      language-name: language-name,
      community-name: community-name,
      description: description,
      founder: tx-sender,
      creation-block: stacks-block-height,
      member-count: u1,
      governance-type: governance-type,
      active: true
    })
    
    ;; Add founder as elder member
    (map-set community-members { community-id: community-id, member: tx-sender } {
      member-type: "elder",
      join-block: stacks-block-height,
      contribution-score: u100,
      teaching-authorized: true,
      voting-power: u10,
      active: true
    })
    
    ;; Initialize cultural protocols
    (map-set cultural-protocols community-id {
      protocol-document: "Default cultural protocols - to be updated by community",
      sacred-content-restrictions: "Respect sacred and ceremonial content",
      teaching-guidelines: "Follow community-approved teaching methods",
      attribution-requirements: "Credit native speakers and cultural sources",
      commercial-use-policy: "Community approval required for commercial use",
      last-updated-block: stacks-block-height
    })
    
    (ok community-id)
  )
)

;; Join community as member
(define-public (join-community
  (community-id uint)
  (member-type (string-ascii 30))
)
  (let
    (
      (community-data (unwrap! (map-get? language-communities community-id) ERR-NOT-FOUND))
    )
    (asserts! (not (is-community-member community-id tx-sender)) ERR-ALREADY-EXISTS)
    (asserts! (> (len member-type) u0) ERR-INVALID-PARAMS)
    
    ;; Add as community member
    (map-set community-members { community-id: community-id, member: tx-sender } {
      member-type: member-type,
      join-block: stacks-block-height,
      contribution-score: u0,
      teaching-authorized: false,
      voting-power: (if (is-eq member-type "elder") u10 u1),
      active: true
    })
    
    ;; Update member count
    (map-set language-communities community-id
      (merge community-data { member-count: (+ (get member-count community-data) u1) })
    )
    
    (ok true)
  )
)

;; Authorize teacher
(define-public (authorize-teacher
  (community-id uint)
  (teacher principal)
  (authorization-level (string-ascii 20))
  (subject-areas (string-ascii 200))
  (restrictions (string-utf8 300))
  (expiry-block (optional uint))
)
  (let
    (
      (authorization-id (increment-authorization-id))
    )
    (asserts! (is-some (map-get? language-communities community-id)) ERR-NOT-FOUND)
    (asserts! (or
      (is-community-elder community-id tx-sender)
      (has-teaching-authority community-id tx-sender)
      (is-contract-admin tx-sender)
    ) ERR-UNAUTHORIZED)
    (asserts! (is-community-member community-id teacher) ERR-NOT-FOUND)
    
    ;; Create teaching authorization
    (map-set teaching-authorizations authorization-id {
      community-id: community-id,
      teacher: teacher,
      authorization-level: authorization-level,
      subject-areas: subject-areas,
      restrictions: restrictions,
      authorized-by: tx-sender,
      authorization-block: stacks-block-height,
      expiry-block: expiry-block,
      active: true
    })
    
    ;; Update member teaching authorization
    (let
      (
        (member-data (unwrap! (map-get? community-members { community-id: community-id, member: teacher }) ERR-NOT-FOUND))
      )
      (map-set community-members { community-id: community-id, member: teacher }
        (merge member-data { teaching-authorized: true })
      )
    )
    
    (ok authorization-id)
  )
)

;; Grant learning access
(define-public (grant-learning-access
  (community-id uint)
  (learner principal)
  (access-level (string-ascii 20))
  (expiry-block (optional uint))
  (payment-required bool)
  (payment-amount uint)
)
  (begin
    (asserts! (is-some (map-get? language-communities community-id)) ERR-NOT-FOUND)
    (asserts! (or
      (is-community-elder community-id tx-sender)
      (has-teaching-authority community-id tx-sender)
    ) ERR-UNAUTHORIZED)
    
    (map-set learning-access { community-id: community-id, learner: learner } {
      access-level: access-level,
      granted-by: tx-sender,
      granted-block: stacks-block-height,
      expiry-block: expiry-block,
      cultural-protocols-agreed: false,
      payment-required: payment-required,
      payment-amount: payment-amount
    })
    
    (ok true)
  )
)

;; Update cultural protocols
(define-public (update-cultural-protocols
  (community-id uint)
  (protocol-document (string-ascii 500))
  (sacred-content-restrictions (string-ascii 300))
  (teaching-guidelines (string-ascii 400))
  (attribution-requirements (string-ascii 200))
  (commercial-use-policy (string-ascii 100))
)
  (begin
    (asserts! (is-some (map-get? language-communities community-id)) ERR-NOT-FOUND)
    (asserts! (is-community-elder community-id tx-sender) ERR-UNAUTHORIZED)
    
    (map-set cultural-protocols community-id {
      protocol-document: protocol-document,
      sacred-content-restrictions: sacred-content-restrictions,
      teaching-guidelines: teaching-guidelines,
      attribution-requirements: attribution-requirements,
      commercial-use-policy: commercial-use-policy,
      last-updated-block: stacks-block-height
    })
    
    (ok true)
  )
)

;; Set revenue sharing
(define-public (set-revenue-sharing
  (community-id uint)
  (participant principal)
  (role (string-ascii 30))
  (share-percentage uint)
)
  (begin
    (asserts! (is-some (map-get? language-communities community-id)) ERR-NOT-FOUND)
    (asserts! (is-community-elder community-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= share-percentage u100) ERR-INVALID-PARAMS)
    
    (map-set revenue-sharing { community-id: community-id, participant: participant } {
      role: role,
      share-percentage: share-percentage,
      total-earned: u0,
      last-payment-block: stacks-block-height
    })
    
    (ok true)
  )
)

;; File dispute
(define-public (file-dispute
  (community-id uint)
  (defendant principal)
  (dispute-type (string-ascii 40))
  (description (string-utf8 1000))
  (evidence (optional (string-ascii 300)))
)
  (let
    (
      (dispute-id (increment-dispute-id))
    )
    (asserts! (is-some (map-get? language-communities community-id)) ERR-NOT-FOUND)
    (asserts! (is-community-member community-id tx-sender) ERR-UNAUTHORIZED)
    (asserts! (not (is-eq tx-sender defendant)) ERR-INVALID-PARAMS)
    
    (map-set disputes dispute-id {
      community-id: community-id,
      plaintiff: tx-sender,
      defendant: defendant,
      dispute-type: dispute-type,
      description: description,
      evidence: evidence,
      filed-block: stacks-block-height,
      status: "open",
      mediator: none,
      resolution: none,
      resolution-block: none
    })
    
    (ok dispute-id)
  )
)

;; Resolve dispute
(define-public (resolve-dispute
  (dispute-id uint)
  (resolution (string-utf8 500))
  (status (string-ascii 20))
)
  (let
    (
      (dispute-data (unwrap! (map-get? disputes dispute-id) ERR-NOT-FOUND))
    )
    (asserts! (or
      (is-community-elder (get community-id dispute-data) tx-sender)
      (is-authorized-mediator tx-sender)
    ) ERR-UNAUTHORIZED)
    
    (map-set disputes dispute-id
      (merge dispute-data {
        status: status,
        mediator: (some tx-sender),
        resolution: (some resolution),
        resolution-block: (some stacks-block-height)
      })
    )
    
    (ok true)
  )
)

;; Authorize mediator (admin only)
(define-public (authorize-mediator (mediator principal))
  (begin
    (asserts! (is-contract-admin tx-sender) ERR-UNAUTHORIZED)
    (map-set authorized-mediators mediator true)
    (ok true)
  )
)

;; Read-only Functions

;; Get community information
(define-read-only (get-community (community-id uint))
  (map-get? language-communities community-id)
)

;; Get member information
(define-read-only (get-member-info (community-id uint) (member principal))
  (map-get? community-members { community-id: community-id, member: member })
)

;; Get teaching authorization
(define-read-only (get-teaching-authorization (authorization-id uint))
  (map-get? teaching-authorizations authorization-id)
)

;; Get learning access
(define-read-only (get-learning-access (community-id uint) (learner principal))
  (map-get? learning-access { community-id: community-id, learner: learner })
)

;; Get cultural protocols
(define-read-only (get-cultural-protocols (community-id uint))
  (map-get? cultural-protocols community-id)
)

;; Get revenue sharing
(define-read-only (get-revenue-sharing (community-id uint) (participant principal))
  (map-get? revenue-sharing { community-id: community-id, participant: participant })
)

;; Get dispute
(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes dispute-id)
)

;; Check if user is authorized mediator
(define-read-only (is-mediator-authorized (mediator principal))
  (is-authorized-mediator mediator)
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; Get next IDs
(define-read-only (get-next-community-id)
  (var-get next-community-id)
)

(define-read-only (get-next-authorization-id)
  (var-get next-authorization-id)
)

(define-read-only (get-next-dispute-id)
  (var-get next-dispute-id)
)
