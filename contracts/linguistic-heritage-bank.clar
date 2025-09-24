;; Linguistic Heritage Bank
;; Oral traditions and language patterns preservation system

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-PARAMS (err u103))
(define-constant ERR-ACCESS-DENIED (err u104))

;; Data Variables
(define-data-var next-language-id uint u1)
(define-data-var next-heritage-id uint u1)
(define-data-var contract-admin principal CONTRACT-OWNER)

;; Data Maps
(define-map languages
  uint ;; language-id
  {
    name: (string-ascii 100),
    description: (string-utf8 500),
    speaker-count: uint,
    endangerment-status: (string-ascii 30),
    geographic-region: (string-ascii 200),
    registrant: principal,
    registration-block: uint,
    active: bool
  }
)

(define-map language-name-to-id (string-ascii 100) uint)

(define-map heritage-records
  uint ;; heritage-id
  {
    language-id: uint,
    record-type: (string-ascii 30), ;; "audio", "text", "story", "ceremony", "grammar"
    title: (string-ascii 200),
    description: (string-utf8 1000),
    cultural-context: (string-utf8 500),
    contributor: principal,
    storage-reference: (string-ascii 300),
    access-level: (string-ascii 20), ;; "public", "community", "restricted", "sacred"
    creation-block: uint,
    verified: bool
  }
)

(define-map language-speakers
  { language-id: uint, speaker: principal }
  {
    speaker-type: (string-ascii 20), ;; "native", "fluent", "learning", "elder"
    contribution-count: uint,
    verified-by: (optional principal),
    registration-block: uint,
    active: bool
  }
)

(define-map cultural-guardians
  { language-id: uint, guardian: principal }
  {
    guardian-type: (string-ascii 30), ;; "elder", "cultural-keeper", "linguistic-expert"
    authorization-level: (string-ascii 20), ;; "full", "limited", "advisory"
    appointed-by: principal,
    appointment-block: uint
  }
)

(define-map preservation-metrics
  uint ;; language-id
  {
    total-records: uint,
    audio-records: uint,
    text-records: uint,
    story-records: uint,
    active-contributors: uint,
    last-update-block: uint
  }
)

(define-map authorized-researchers principal bool)

;; Private Functions
(define-private (is-contract-admin (user principal))
  (is-eq user (var-get contract-admin))
)

(define-private (is-authorized-researcher (user principal))
  (or
    (is-contract-admin user)
    (default-to false (map-get? authorized-researchers user))
  )
)

(define-private (is-cultural-guardian (language-id uint) (user principal))
  (is-some (map-get? cultural-guardians { language-id: language-id, guardian: user }))
)

(define-private (increment-language-id)
  (let ((current-id (var-get next-language-id)))
    (var-set next-language-id (+ current-id u1))
    current-id
  )
)

(define-private (increment-heritage-id)
  (let ((current-id (var-get next-heritage-id)))
    (var-set next-heritage-id (+ current-id u1))
    current-id
  )
)

(define-private (validate-language-data
  (name (string-ascii 100))
  (description (string-utf8 500))
  (speaker-count uint)
  (endangerment-status (string-ascii 30))
  (geographic-region (string-ascii 200))
)
  (and
    (> (len name) u0)
    (> (len description) u10)
    (> (len geographic-region) u0)
    (> (len endangerment-status) u0)
  )
)

(define-private (update-preservation-metrics (language-id uint) (record-type (string-ascii 30)))
  (let
    (
      (current-metrics (default-to
        { total-records: u0, audio-records: u0, text-records: u0, story-records: u0, active-contributors: u0, last-update-block: u0 }
        (map-get? preservation-metrics language-id)
      ))
    )
    (map-set preservation-metrics language-id
      (merge current-metrics
        {
          total-records: (+ (get total-records current-metrics) u1),
          audio-records: (if (is-eq record-type "audio") (+ (get audio-records current-metrics) u1) (get audio-records current-metrics)),
          text-records: (if (is-eq record-type "text") (+ (get text-records current-metrics) u1) (get text-records current-metrics)),
          story-records: (if (is-eq record-type "story") (+ (get story-records current-metrics) u1) (get story-records current-metrics)),
          last-update-block: stacks-block-height
        }
      )
    )
  )
)

;; Public Functions

;; Register a new language
(define-public (register-language
  (name (string-ascii 100))
  (description (string-utf8 500))
  (speaker-count uint)
  (endangerment-status (string-ascii 30))
  (geographic-region (string-ascii 200))
)
  (let
    (
      (language-id (increment-language-id))
    )
    (asserts! (validate-language-data name description speaker-count endangerment-status geographic-region) ERR-INVALID-PARAMS)
    (asserts! (is-none (map-get? language-name-to-id name)) ERR-ALREADY-EXISTS)
    
    ;; Store language data
    (map-set languages language-id {
      name: name,
      description: description,
      speaker-count: speaker-count,
      endangerment-status: endangerment-status,
      geographic-region: geographic-region,
      registrant: tx-sender,
      registration-block: stacks-block-height,
      active: true
    })
    
    ;; Map name to ID
    (map-set language-name-to-id name language-id)
    
    ;; Initialize preservation metrics
    (map-set preservation-metrics language-id {
      total-records: u0,
      audio-records: u0,
      text-records: u0,
      story-records: u0,
      active-contributors: u0,
      last-update-block: stacks-block-height
    })
    
    ;; Register the language creator as a speaker
    (map-set language-speakers { language-id: language-id, speaker: tx-sender } {
      speaker-type: "native",
      contribution-count: u0,
      verified-by: none,
      registration-block: stacks-block-height,
      active: true
    })
    
    (ok language-id)
  )
)

;; Add heritage record
(define-public (add-heritage-record
  (language-id uint)
  (record-type (string-ascii 30))
  (title (string-ascii 200))
  (description (string-utf8 1000))
  (cultural-context (string-utf8 500))
  (storage-reference (string-ascii 300))
  (access-level (string-ascii 20))
)
  (let
    (
      (heritage-id (increment-heritage-id))
    )
    (asserts! (is-some (map-get? languages language-id)) ERR-NOT-FOUND)
    (asserts! (> (len title) u0) ERR-INVALID-PARAMS)
    (asserts! (> (len description) u10) ERR-INVALID-PARAMS)
    
    ;; Check if user is authorized to add records
    (asserts! (or
      (is-some (map-get? language-speakers { language-id: language-id, speaker: tx-sender }))
      (is-cultural-guardian language-id tx-sender)
      (is-authorized-researcher tx-sender)
    ) ERR-ACCESS-DENIED)
    
    ;; Store heritage record
    (map-set heritage-records heritage-id {
      language-id: language-id,
      record-type: record-type,
      title: title,
      description: description,
      cultural-context: cultural-context,
      contributor: tx-sender,
      storage-reference: storage-reference,
      access-level: access-level,
      creation-block: stacks-block-height,
      verified: false
    })
    
    ;; Update preservation metrics
    (update-preservation-metrics language-id record-type)
    
    (ok heritage-id)
  )
)

;; Register as language speaker
(define-public (register-speaker
  (language-id uint)
  (speaker-type (string-ascii 20))
)
  (begin
    (asserts! (is-some (map-get? languages language-id)) ERR-NOT-FOUND)
    (asserts! (> (len speaker-type) u0) ERR-INVALID-PARAMS)
    
    (map-set language-speakers { language-id: language-id, speaker: tx-sender } {
      speaker-type: speaker-type,
      contribution-count: u0,
      verified-by: none,
      registration-block: stacks-block-height,
      active: true
    })
    
    (ok true)
  )
)

;; Appoint cultural guardian
(define-public (appoint-guardian
  (language-id uint)
  (guardian principal)
  (guardian-type (string-ascii 30))
  (authorization-level (string-ascii 20))
)
  (let
    (
      (language-data (unwrap! (map-get? languages language-id) ERR-NOT-FOUND))
    )
    (asserts! (or
      (is-eq tx-sender (get registrant language-data))
      (is-cultural-guardian language-id tx-sender)
      (is-contract-admin tx-sender)
    ) ERR-UNAUTHORIZED)
    
    (map-set cultural-guardians { language-id: language-id, guardian: guardian } {
      guardian-type: guardian-type,
      authorization-level: authorization-level,
      appointed-by: tx-sender,
      appointment-block: stacks-block-height
    })
    
    (ok true)
  )
)

;; Verify heritage record
(define-public (verify-heritage-record (heritage-id uint) (verified bool))
  (let
    (
      (record-data (unwrap! (map-get? heritage-records heritage-id) ERR-NOT-FOUND))
    )
    (asserts! (or
      (is-cultural-guardian (get language-id record-data) tx-sender)
      (is-authorized-researcher tx-sender)
    ) ERR-UNAUTHORIZED)
    
    (map-set heritage-records heritage-id
      (merge record-data { verified: verified })
    )
    
    (ok true)
  )
)

;; Authorize researcher (admin only)
(define-public (authorize-researcher (researcher principal))
  (begin
    (asserts! (is-contract-admin tx-sender) ERR-UNAUTHORIZED)
    (map-set authorized-researchers researcher true)
    (ok true)
  )
)

;; Read-only Functions

;; Get language by ID
(define-read-only (get-language (language-id uint))
  (map-get? languages language-id)
)

;; Get language ID by name
(define-read-only (get-language-id-by-name (name (string-ascii 100)))
  (map-get? language-name-to-id name)
)

;; Get heritage record
(define-read-only (get-heritage-record (heritage-id uint))
  (map-get? heritage-records heritage-id)
)

;; Get speaker information
(define-read-only (get-speaker-info (language-id uint) (speaker principal))
  (map-get? language-speakers { language-id: language-id, speaker: speaker })
)

;; Get guardian information
(define-read-only (get-guardian-info (language-id uint) (guardian principal))
  (map-get? cultural-guardians { language-id: language-id, guardian: guardian })
)

;; Get preservation metrics
(define-read-only (get-preservation-metrics (language-id uint))
  (map-get? preservation-metrics language-id)
)

;; Check if user is authorized researcher
(define-read-only (is-researcher-authorized (researcher principal))
  (is-authorized-researcher researcher)
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; Get next IDs
(define-read-only (get-next-language-id)
  (var-get next-language-id)
)

(define-read-only (get-next-heritage-id)
  (var-get next-heritage-id)
)
