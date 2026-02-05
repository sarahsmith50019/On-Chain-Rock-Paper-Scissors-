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
(define-constant ERR-CHALLENGE-NOT-FOUND (err u112))
(define-constant ERR-CHALLENGE-EXPIRED (err u113))
(define-constant ERR-CHALLENGE-ALREADY-ACCEPTED (err u114))
(define-constant ERR-INVALID-SKILL-RANGE (err u115))
(define-constant ERR-SKILL-MISMATCH (err u116))
(define-constant ERR-GAME-NOT-STALE (err u117))

(define-constant OUTCOME-WIN u1)
(define-constant OUTCOME-LOSS u2)
(define-constant OUTCOME-TIE u3)
(define-constant PHASE-CANCELLED u4)

(define-constant ROCK u1)
(define-constant PAPER u2)
(define-constant SCISSORS u3)

(define-constant PHASE-COMMITMENT u1)
(define-constant PHASE-REVEAL u2)
(define-constant PHASE-FINISHED u3)

(define-constant REVEAL-TIMEOUT u100)
(define-constant CHALLENGE-TIMEOUT u1000)
(define-constant GAME-STALE-TIMEOUT u144)

(define-constant CHALLENGE-STATUS-OPEN u1)
(define-constant CHALLENGE-STATUS-ACCEPTED u2)
(define-constant CHALLENGE-STATUS-CANCELLED u3)

(define-constant EVENT-GAME-CREATED u1)
(define-constant EVENT-GAME-JOINED u2)
(define-constant EVENT-CHOICE-COMMITTED u3)
(define-constant EVENT-CHOICE-REVEALED u4)
(define-constant EVENT-GAME-FINISHED u5)
(define-constant EVENT-TIMEOUT-CLAIMED u6)
(define-constant EVENT-PLAYER-REGISTERED u7)
(define-constant EVENT-STATS-UPDATED u8)
(define-constant EVENT-GAME-CANCELLED u9)

(define-data-var game-counter uint u0)
(define-data-var event-counter uint u0)
(define-data-var total-players uint u0)
(define-data-var challenge-counter uint u0)

(define-map player-stats principal {
  total-games: uint,
  wins: uint,
  losses: uint,
  ties: uint,
  skill-rating: uint,
  total-staked: uint,
  total-won: uint,
  joined-at: uint
})

(define-map leaderboard uint principal)

(define-map challenges uint {
  challenger: principal,
  stake: uint,
  min-skill-rating: uint,
  max-skill-rating: uint,
  status: uint,
  created-at: uint,
  accepted-by: (optional principal),
  game-id: (optional uint)
})

(define-map open-challenges-list uint (list 50 uint))

(define-map events uint {
  event-type: uint,
  block-height: uint,
  game-id: (optional uint),
  player: (optional principal),
  player2: (optional principal),
  data1: (optional uint),
  data2: (optional uint),
  data3: (optional uint)
})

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
  revealed2: bool,
  p2-joined: bool
})

(define-map player-games principal (list 100 uint))

(define-map player-events principal (list 200 uint))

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
      revealed2: false,
      p2-joined: false
    })
    (var-set game-counter game-id)
    (map-set player-games tx-sender 
      (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-games tx-sender)) game-id) u100)))
    (map-set player-games player2
      (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-games player2)) game-id) u100)))
    (emit-event EVENT-GAME-CREATED (some game-id) (some tx-sender) (some player2) (some stake) none none)
    (ok game-id)
  )
)

(define-public (join-game (game-id uint))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get player2 game)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get phase game) PHASE-COMMITMENT) ERR-INVALID-PHASE)
    (asserts! (>= (stx-get-balance tx-sender) (get stake game)) ERR-INSUFFICIENT-STAKE)
    (try! (stx-transfer? (get stake game) tx-sender (as-contract tx-sender)))
    (map-set games game-id (merge game { p2-joined: true }))
    (emit-event EVENT-GAME-JOINED (some game-id) (some tx-sender) (some (get player1 game)) (some (get stake game)) none none)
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
    (emit-event EVENT-CHOICE-COMMITTED (some game-id) (some tx-sender) none none none none)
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
      
      (emit-event EVENT-CHOICE-REVEALED (some game-id) (some tx-sender) none (some choice) none none)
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
      (unwrap-panic (update-player-stats (get player1 game) (get player2 game) (some winner) (get stake game)))
      (map-set games game-id (merge game { 
        phase: PHASE-FINISHED,
        winner: (some winner)
      }))
      (emit-event EVENT-TIMEOUT-CLAIMED (some game-id) (some tx-sender) (some winner) (some (get stake game)) none none)
      (ok true)
    )
  )
)

(define-public (forfeit-game (game-id uint))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq (get phase game) PHASE-REVEAL) ERR-INVALID-PHASE)
    (asserts! (or (is-eq tx-sender (get player1 game)) (is-eq tx-sender (get player2 game))) ERR-UNAUTHORIZED)
    (let ((opponent (if (is-eq tx-sender (get player1 game)) (get player2 game) (get player1 game))))
      (try! (as-contract (stx-transfer? (* (get stake game) u2) tx-sender opponent)))
      (unwrap-panic (update-player-stats (get player1 game) (get player2 game) (some opponent) (get stake game)))
      (map-set games game-id (merge game {
        phase: PHASE-FINISHED,
        winner: (some opponent)
      }))
      (emit-event EVENT-GAME-FINISHED (some game-id) (some opponent) none (some (get stake game)) (get choice1 game) (get choice2 game))
      (ok true)
    )
  )
)

(define-public (create-open-challenge (stake uint) (min-skill-rating uint) (max-skill-rating uint))
  (let ((challenge-id (+ (var-get challenge-counter) u1)))
    (asserts! (<= min-skill-rating max-skill-rating) ERR-INVALID-SKILL-RANGE)
    (asserts! (>= (stx-get-balance tx-sender) stake) ERR-INSUFFICIENT-STAKE)
    (try! (stx-transfer? stake tx-sender (as-contract tx-sender)))
    (map-set challenges challenge-id {
      challenger: tx-sender,
      stake: stake,
      min-skill-rating: min-skill-rating,
      max-skill-rating: max-skill-rating,
      status: CHALLENGE-STATUS-OPEN,
      created-at: stacks-block-height,
      accepted-by: none,
      game-id: none
    })
    (var-set challenge-counter challenge-id)
    (add-to-open-challenges challenge-id)
    (ok challenge-id)
  )
)

(define-public (accept-challenge (challenge-id uint))
  (let ((challenge (unwrap! (map-get? challenges challenge-id) ERR-CHALLENGE-NOT-FOUND)))
    (asserts! (is-eq (get status challenge) CHALLENGE-STATUS-OPEN) ERR-CHALLENGE-ALREADY-ACCEPTED)
    (asserts! (not (is-eq tx-sender (get challenger challenge))) ERR-BOTH-PLAYERS-SAME)
    (asserts! (<= (- stacks-block-height (get created-at challenge)) CHALLENGE-TIMEOUT) ERR-CHALLENGE-EXPIRED)
    
    (let ((acceptor-stats (default-to {
            total-games: u0,
            wins: u0,
            losses: u0,
            ties: u0,
            skill-rating: u1000,
            total-staked: u0,
            total-won: u0,
            joined-at: stacks-block-height
          } (map-get? player-stats tx-sender))))
      (asserts! (and (>= (get skill-rating acceptor-stats) (get min-skill-rating challenge))
                     (<= (get skill-rating acceptor-stats) (get max-skill-rating challenge)))
                ERR-SKILL-MISMATCH)
      
      (asserts! (>= (stx-get-balance tx-sender) (get stake challenge)) ERR-INSUFFICIENT-STAKE)
      (try! (stx-transfer? (get stake challenge) tx-sender (as-contract tx-sender)))
      
      (let ((game-id (+ (var-get game-counter) u1)))
        (map-set games game-id {
          player1: (get challenger challenge),
          player2: tx-sender,
          stake: (get stake challenge),
          phase: PHASE-COMMITMENT,
          winner: none,
          created-at: stacks-block-height,
          commitment1: none,
          commitment2: none,
          choice1: none,
          choice2: none,
          revealed1: false,
          revealed2: false,
          p2-joined: true
        })
        (var-set game-counter game-id)
        (map-set player-games (get challenger challenge)
          (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-games (get challenger challenge))) game-id) u100)))
        (map-set player-games tx-sender
          (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-games tx-sender)) game-id) u100)))
        
        (map-set challenges challenge-id (merge challenge {
          status: CHALLENGE-STATUS-ACCEPTED,
          accepted-by: (some tx-sender),
          game-id: (some game-id)
        }))
        (remove-from-open-challenges challenge-id)
        (emit-event EVENT-GAME-CREATED (some game-id) (some (get challenger challenge)) (some tx-sender) (some (get stake challenge)) none none)
        (ok game-id)
      )
    )
  )
)

(define-public (cancel-challenge (challenge-id uint))
  (let ((challenge (unwrap! (map-get? challenges challenge-id) ERR-CHALLENGE-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get challenger challenge)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get status challenge) CHALLENGE-STATUS-OPEN) ERR-CHALLENGE-ALREADY-ACCEPTED)
    
    (try! (as-contract (stx-transfer? (get stake challenge) tx-sender (get challenger challenge))))
    (map-set challenges challenge-id (merge challenge {
      status: CHALLENGE-STATUS-CANCELLED
    }))
    (remove-from-open-challenges challenge-id)
    (ok true)
  )
)

(define-public (cancel-stale-game (game-id uint))
  (let ((game (unwrap! (map-get? games game-id) ERR-GAME-NOT-FOUND)))
    (asserts! (is-eq (get phase game) PHASE-COMMITMENT) ERR-INVALID-PHASE)
    (asserts! (> (- stacks-block-height (get created-at game)) GAME-STALE-TIMEOUT) ERR-GAME-NOT-STALE)
    (asserts! (or (is-eq tx-sender (get player1 game)) (is-eq tx-sender (get player2 game))) ERR-UNAUTHORIZED)
    
    (if (get p2-joined game)
      (begin
        ;; Both joined, refund both
        (try! (as-contract (stx-transfer? (get stake game) tx-sender (get player1 game))))
        (try! (as-contract (stx-transfer? (get stake game) tx-sender (get player2 game))))
      )
      (begin
        ;; Only P1 joined (P1 is always the creator in create-game scenario)
        (try! (as-contract (stx-transfer? (get stake game) tx-sender (get player1 game))))
      )
    )
    
    (map-set games game-id (merge game { 
      phase: PHASE-CANCELLED,
      winner: none
    }))
    (emit-event EVENT-GAME-CANCELLED (some game-id) none none (some (get stake game)) none none)
    (ok true)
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
        
        (unwrap-panic (update-player-stats (get player1 game) (get player2 game) winner (get stake game)))
        (emit-event EVENT-GAME-FINISHED (some game-id) winner none (some stake) (get choice1 game) (get choice2 game))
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

(define-private (update-player-stats (player1 principal) (player2 principal) (winner (optional principal)) (stake uint))
  (begin
    (register-player-if-new player1)
    (register-player-if-new player2)
    
    (let ((player1-stats (unwrap-panic (map-get? player-stats player1)))
          (player2-stats (unwrap-panic (map-get? player-stats player2))))
      
      (if (is-some winner)
        (if (is-eq (unwrap-panic winner) player1)
          (begin
            (map-set player-stats player1 (merge player1-stats {
              total-games: (+ (get total-games player1-stats) u1),
              wins: (+ (get wins player1-stats) u1),
              skill-rating: (+ (get skill-rating player1-stats) u10),
              total-staked: (+ (get total-staked player1-stats) stake),
              total-won: (+ (get total-won player1-stats) (* stake u2))
            }))
            (map-set player-stats player2 (merge player2-stats {
              total-games: (+ (get total-games player2-stats) u1),
              losses: (+ (get losses player2-stats) u1),
              skill-rating: (if (>= (get skill-rating player2-stats) u5) 
                             (- (get skill-rating player2-stats) u5) u0),
              total-staked: (+ (get total-staked player2-stats) stake)
            }))
          )
          (begin
            (map-set player-stats player2 (merge player2-stats {
              total-games: (+ (get total-games player2-stats) u1),
              wins: (+ (get wins player2-stats) u1),
              skill-rating: (+ (get skill-rating player2-stats) u10),
              total-staked: (+ (get total-staked player2-stats) stake),
              total-won: (+ (get total-won player2-stats) (* stake u2))
            }))
            (map-set player-stats player1 (merge player1-stats {
              total-games: (+ (get total-games player1-stats) u1),
              losses: (+ (get losses player1-stats) u1),
              skill-rating: (if (>= (get skill-rating player1-stats) u5) 
                             (- (get skill-rating player1-stats) u5) u0),
              total-staked: (+ (get total-staked player1-stats) stake)
            }))
          )
        )
        (begin
          (map-set player-stats player1 (merge player1-stats {
            total-games: (+ (get total-games player1-stats) u1),
            ties: (+ (get ties player1-stats) u1),
            skill-rating: (+ (get skill-rating player1-stats) u2),
            total-staked: (+ (get total-staked player1-stats) stake)
          }))
          (map-set player-stats player2 (merge player2-stats {
            total-games: (+ (get total-games player2-stats) u1),
            ties: (+ (get ties player2-stats) u1),
            skill-rating: (+ (get skill-rating player2-stats) u2),
            total-staked: (+ (get total-staked player2-stats) stake)
          }))
        )
      )
    )
    (ok true)
  )
)

(define-private (register-player-if-new (player principal))
  (if (is-none (map-get? player-stats player))
    (begin
      (map-set player-stats player {
        total-games: u0,
        wins: u0,
        losses: u0,
        ties: u0,
        skill-rating: u1000,
        total-staked: u0,
        total-won: u0,
        joined-at: stacks-block-height
      })
      (var-set total-players (+ (var-get total-players) u1))
      (emit-event EVENT-PLAYER-REGISTERED none (some player) none none none none)
      true
    )
    true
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

(define-read-only (get-player-stats (player principal))
  (map-get? player-stats player)
)

(define-read-only (get-player-win-rate (player principal))
  (match (map-get? player-stats player)
    stats (if (> (get total-games stats) u0)
            (some (/ (* (get wins stats) u10000) (get total-games stats)))
            (some u0))
    none
  )
)

(define-read-only (get-player-ranking (player principal))
  (match (map-get? player-stats player)
    stats (some (calculate-player-rank (get skill-rating stats)))
    none
  )
)

(define-read-only (get-total-players)
  (var-get total-players)
)

(define-read-only (get-leaderboard-at (rank uint))
  (map-get? leaderboard rank)
)

(define-private (calculate-player-rank (skill-rating uint))
  (if (>= skill-rating u2000) u1
    (if (>= skill-rating u1500) u2
      (if (>= skill-rating u1200) u3
        (if (>= skill-rating u1000) u4
          (if (>= skill-rating u800) u5
            (if (>= skill-rating u600) u6
              (if (>= skill-rating u400) u7
                u8
              )
            )
          )
        )
      )
    )
  )
)

(define-private (emit-event (event-type uint) (game-id (optional uint)) (player (optional principal)) (player2 (optional principal)) (data1 (optional uint)) (data2 (optional uint)) (data3 (optional uint)))
  (let ((event-id (+ (var-get event-counter) u1)))
    (map-set events event-id {
      event-type: event-type,
      block-height: stacks-block-height,
      game-id: game-id,
      player: player,
      player2: player2,
      data1: data1,
      data2: data2,
      data3: data3
    })
    (var-set event-counter event-id)
    (if (is-some player)
      (map-set player-events (unwrap-panic player)
        (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-events (unwrap-panic player))) event-id) u200)))
      true
    )
    (if (is-some player2)
      (map-set player-events (unwrap-panic player2)
        (unwrap-panic (as-max-len? (append (default-to (list) (map-get? player-events (unwrap-panic player2))) event-id) u200)))
      true
    )
    event-id
  )
)

(define-read-only (get-event (event-id uint))
  (map-get? events event-id)
)

(define-read-only (get-events-for-player (player principal))
  (default-to (list) (map-get? player-events player))
)

(define-read-only (get-event-count)
  (var-get event-counter)
)

(define-read-only (get-latest-event)
  (let ((latest-id (var-get event-counter)))
    (if (> latest-id u0)
      (map-get? events latest-id)
      none
    )
  )
)

(define-read-only (get-event-type-name (event-type uint))
  (if (is-eq event-type EVENT-GAME-CREATED) "game-created"
    (if (is-eq event-type EVENT-GAME-JOINED) "game-joined"
      (if (is-eq event-type EVENT-CHOICE-COMMITTED) "choice-committed"
        (if (is-eq event-type EVENT-CHOICE-REVEALED) "choice-revealed"
          (if (is-eq event-type EVENT-GAME-FINISHED) "game-finished"
            (if (is-eq event-type EVENT-TIMEOUT-CLAIMED) "timeout-claimed"
              (if (is-eq event-type EVENT-PLAYER-REGISTERED) "player-registered"
                (if (is-eq event-type EVENT-STATS-UPDATED) "stats-updated"
                  (if (is-eq event-type EVENT-GAME-CANCELLED) "game-cancelled"
                    "unknown"
                  )
                )
              )
            )
          )
        )
      )
    )
  )
)

(define-private (add-to-open-challenges (challenge-id uint))
  true
)

(define-private (remove-from-open-challenges (challenge-id uint))
  true
)

(define-read-only (get-challenge (challenge-id uint))
  (map-get? challenges challenge-id)
)



(define-read-only (get-challenge-count)
  (var-get challenge-counter)
)

(define-read-only (is-challenge-valid (challenge-id uint) (player-skill uint))
  (match (map-get? challenges challenge-id)
    challenge (and (is-eq (get status challenge) CHALLENGE-STATUS-OPEN)
                   (>= player-skill (get min-skill-rating challenge))
                   (<= player-skill (get max-skill-rating challenge))
                   (<= (- stacks-block-height (get created-at challenge)) CHALLENGE-TIMEOUT))
    false
  )
)
