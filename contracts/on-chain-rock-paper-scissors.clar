(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-GAME-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PHASE (err u102))
(define-constant ERR-ALREADY-COMMITTED (err u103))
(define-constant ERR-ALREADY-REVEALED (err u104))
(define-constant ERR-INVALID-CHOICE (err u105))
(define-constant ERR-INVALID-SECRET (err u106))
(define-constant ERR-COMMITMENT-MISMATCH (err u107))
(define-constant ERR-GAME-ALREADY-EXISTS (err u108))
(define-constant ERR-INSUFFICIENT-STAKE (err u109))
(define-constant ERR-REVEAL-TIMEOUT (err u110))
(define-constant ERR-BOTH-PLAYERS-SAME (err u111))

(define-constant ROCK u1)
(define-constant PAPER u2)
(define-constant SCISSORS u3)

(define-constant PHASE-COMMITMENT u1)
(define-constant PHASE-REVEAL u2)
(define-constant PHASE-FINISHED u3)

(define-constant REVEAL-TIMEOUT u100)

(define-data-var game-counter uint u0)

(define-map games uint {
  player1: principal,
  player2: principal,
  stake: uint,
  phase: uint,
  winner: (optional principal),
  created-at: uint,
  commitment1: (optional (buff 32)),
  commitment2: (optional (buff 32)),
  choice1: (optional uint),
  choice2: (optional uint),
  revealed1: bool,
  revealed2: bool
})

(define-map player-games principal (list 100 uint))

(define-public (create-game (player2 principal) (stake uint))
  (let ((game-id (+ (var-get game-counter) u1)))
    (asserts! (not (is-eq tx-sender player2)) ERR-BOTH-PLAYERS-SAME)
    (asserts! (>= (stx-get-balance tx-sender) stake) ERR-INSUFFICIENT-STAKE)
    (try! (stx-transfer? stake tx-sender (as-contract tx-sender)))
    (map-set games game-id {
      player1: tx-sender,
      player2: player2,
      stake: stake,
      phase: PHASE-COMMITMENT,
      winner: none,
      created-at: stacks-block-height,
      commitment1: none,
      commitment2: none,
      choice1: none,
      choice2: none,
      revealed1: false,
      revealed2: false
    })
    (var-set game-counter game-id)
    (map-set player-games tx-sender 
      (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-games tx-sender)) game-id) u100)))
    (map-set player-games player2
      (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-games player2)) game-id) u100)))
    (ok game-id)
  )
)

(define-public (join-game (game-id uint))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get player2 game)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get phase game) PHASE-COMMITMENT) ERR-INVALID-PHASE)
    (asserts! (>= (stx-get-balance tx-sender) (get stake game)) ERR-INSUFFICIENT-STAKE)
    (try! (stx-transfer? (get stake game) tx-sender (as-contract tx-sender)))
    (ok true)
  )
)

(define-public (commit-choice (game-id uint) (commitment (buff 32)))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq (get phase game) PHASE-COMMITMENT) ERR-INVALID-PHASE)
    (asserts! (or (is-eq tx-sender (get player1 game)) (is-eq tx-sender (get player2 game))) ERR-UNAUTHORIZED)
    
    (if (is-eq tx-sender (get player1 game))
      (begin
        (asserts! (is-none (get commitment1 game)) ERR-ALREADY-COMMITTED)
        (map-set games game-id (merge game { commitment1: (some commitment) }))
        (if (is-some (get commitment2 game))
          (map-set games game-id (merge game { 
            commitment1: (some commitment),
            phase: PHASE-REVEAL 
          }))
          true
        )
      )
      (begin
        (asserts! (is-none (get commitment2 game)) ERR-ALREADY-COMMITTED)
        (map-set games game-id (merge game { commitment2: (some commitment) }))
        (if (is-some (get commitment1 game))
          (map-set games game-id (merge game { 
            commitment2: (some commitment),
            phase: PHASE-REVEAL 
          }))
          true
        )
      )
    )
    (ok true)
  )
)

(define-public (reveal-choice (game-id uint) (choice uint) (secret (buff 32)))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq (get phase game) PHASE-REVEAL) ERR-INVALID-PHASE)
    (asserts! (or (and (>= choice u1) (<= choice u3))) ERR-INVALID-CHOICE)
    (asserts! (or (is-eq tx-sender (get player1 game)) (is-eq tx-sender (get player2 game))) ERR-UNAUTHORIZED)
    
    (let ((computed-hash (sha256 (concat (unwrap-panic (to-consensus-buff? choice)) secret))))
      (if (is-eq tx-sender (get player1 game))
        (begin
          (asserts! (not (get revealed1 game)) ERR-ALREADY-REVEALED)
          (asserts! (is-eq (some computed-hash) (get commitment1 game)) ERR-COMMITMENT-MISMATCH)
          (map-set games game-id (merge game { 
            choice1: (some choice),
            revealed1: true 
          }))
        )
        (begin
          (asserts! (not (get revealed2 game)) ERR-ALREADY-REVEALED)
          (asserts! (is-eq (some computed-hash) (get commitment2 game)) ERR-COMMITMENT-MISMATCH)
          (map-set games game-id (merge game { 
            choice2: (some choice),
            revealed2: true 
          }))
        )
      )
      
      (let ((updated-game (unwrap-panic (map-get? games game-id))))
        (if (and (get revealed1 updated-game) (get revealed2 updated-game))
          (finalize-game game-id)
          (ok true)
        )
      )
    )
  )
)

(define-public (claim-timeout (game-id uint))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq (get phase game) PHASE-REVEAL) ERR-INVALID-PHASE)
    (asserts! (> (- stacks-block-height (get created-at game)) REVEAL-TIMEOUT) ERR-REVEAL-TIMEOUT)
    (asserts! (or (is-eq tx-sender (get player1 game)) (is-eq tx-sender (get player2 game))) ERR-UNAUTHORIZED)
    
    (let ((winner (if (and (get revealed1 game) (not (get revealed2 game)))
                    (get player1 game)
                    (if (and (get revealed2 game) (not (get revealed1 game)))
                      (get player2 game)
                      CONTRACT-OWNER))))
      (try! (as-contract (stx-transfer? (* (get stake game) u2) tx-sender winner)))
      (map-set games game-id (merge game { 
        phase: PHASE-FINISHED,
        winner: (some winner)
      }))
      (ok true)
    )
  )
)

(define-private (finalize-game (game-id uint))
  (let ((game (unwrap-panic (map-get? games game-id))))
    (let ((choice1 (unwrap-panic (get choice1 game)))
          (choice2 (unwrap-panic (get choice2 game)))
          (player1 (get player1 game))
          (player2 (get player2 game))
          (stake (get stake game)))
      
      (let ((winner (determine-winner choice1 choice2 player1 player2)))
        (if (is-some winner)
          (try! (as-contract (stx-transfer? (* stake u2) tx-sender (unwrap-panic winner))))
          (begin
            (try! (as-contract (stx-transfer? stake tx-sender player1)))
            (try! (as-contract (stx-transfer? stake tx-sender player2)))
          )
        )
        
        (map-set games game-id (merge game { 
          phase: PHASE-FINISHED,
          winner: winner
        }))
        (ok true)
      )
    )
  )
)

(define-private (determine-winner (choice1 uint) (choice2 uint) (player1 principal) (player2 principal))
  (if (is-eq choice1 choice2)
    none
    (if (or (and (is-eq choice1 ROCK) (is-eq choice2 SCISSORS))
            (and (is-eq choice1 PAPER) (is-eq choice2 ROCK))
            (and (is-eq choice1 SCISSORS) (is-eq choice2 PAPER)))
      (some player1)
      (some player2)
    )
  )
)

(define-read-only (get-game (game-id uint))
  (map-get? games game-id)
)

(define-read-only (get-player-games (player principal))
  (default-to (list) (map-get? player-games player))
)

(define-read-only (get-game-count)
  (var-get game-counter)
)

(define-read-only (hash-choice (choice uint) (secret (buff 32)))
  (sha256 (concat (unwrap-panic (to-consensus-buff? choice)) secret))
)
