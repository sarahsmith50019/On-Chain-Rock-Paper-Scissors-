# 🪨📄✂️ On-Chain Rock-Paper-Scissors

A fully decentralized Rock-Paper-Scissors game built on the Stacks blockchain using Clarity smart contracts. This implementation teaches **commitment schemes** - a fundamental cryptographic concept where players commit to their choices before revealing them.

## 🎯 How It Works

### 🔐 Commitment Scheme
1. **Commit Phase**: Players submit a hash of their choice + secret
2. **Reveal Phase**: Players reveal their actual choice and secret
3. **Verification**: Contract verifies the reveals match the commitments
4. **Winner Selection**: Determine winner based on Rock-Paper-Scissors rules

### 🎮 Game Flow
```
Player 1 creates game → Player 2 joins → Both commit → Both reveal → Winner determined
```

## 🚀 Quick Start

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) installed
- STX tokens for staking

### Installation
```bash
git clone <repository-url>
cd on-chain-rock-paper-scissors
clarinet console
```

## 📋 Contract Functions

### 🎲 Game Creation & Management

#### `create-game`
```clarity
(create-game player2 stake)
```
Creates a new game with specified opponent and stake amount.

#### `join-game`
```clarity
(join-game game-id)
```
Player 2 joins an existing game by matching the stake.

### 🤝 Commitment Phase

#### `commit-choice`
```clarity
(commit-choice game-id commitment)
```
Submit your choice commitment (hash of choice + secret).

**Example:**
```clarity
;; To commit Rock (1) with secret "my-secret"
(commit-choice u1 (sha256 (concat 0x01 "my-secret")))
```

### 🎭 Reveal Phase

#### `reveal-choice`
```clarity
(reveal-choice game-id choice secret)
```
Reveal your choice and secret to prove your commitment.

**Choices:**
- 🪨 Rock: `u1`
- 📄 Paper: `u2`
- ✂️ Scissors: `u3`

### ⏰ Timeout Mechanism

#### `claim-timeout`
```clarity
(claim-timeout game-id)
```
Claim victory if opponent fails to reveal within timeout period.

## 🔍 Read-Only Functions

### `get-game`
```clarity
(get-game game-id)
```
Get complete game information including phase, players, and results.

### `get-player-games`
```clarity
(get-player-games player)
```
Get all games for a specific player.

### `hash-choice`
```clarity
(hash-choice choice secret)
```
Helper function to generate commitment hash.

## 🎯 Usage Examples

### Creating and Playing a Game

```clarity
;; 1. Player 1 creates game with 1000 uSTX stake
(contract-call? .on-chain-rock-paper-scissors create-game 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 u1000)

;; 2. Player 2 joins the game
(contract-call? .on-chain-rock-paper-scissors join-game u1)

;; 3. Player 1 commits to Rock with secret
(contract-call? .on-chain-rock-paper-scissors commit-choice u1 
  (sha256 (concat 0x01 "player1secret")))

;; 4. Player 2 commits to Paper with secret
(contract-call? .on-chain-rock-paper-scissors commit-choice u1 
  (sha256 (concat 0x02 "player2secret")))

;; 5. Player 1 reveals
(contract-call? .on-chain-rock-paper-scissors reveal-choice u1 u1 "player1secret")

;; 6. Player 2 reveals (Paper beats Rock - Player 2 wins!)
(contract-call? .on-chain-rock-paper-scissors reveal-choice u1 u2 "player2secret")
```

### Generating Commitments

```clarity
;; Rock (1) with secret "mysecret123"
(hash-choice u1 "mysecret123")

;; Paper (2) with secret "anothersecret"
(hash-choice u2 "anothersecret")

;; Scissors (3) with secret "topsecret"
(hash-choice u3 "topsecret")
```

## 🏆 Game Rules

| Player 1 | Player 2 | Result |
|----------|----------|--------|
| 🪨 Rock  | ✂️ Scissors | Player 1 Wins |
| 📄 Paper | 🪨 Rock | Player 1 Wins |
| ✂️ Scissors | 📄 Paper | Player 1 Wins |
| Same | Same | Tie (stakes returned) |

## 🔧 Testing

Run the test suite:
```bash
clarinet test
```

## 🛡️ Security Features

- **Commitment Scheme**: Prevents front-running attacks
- **Timeout Protection**: Prevents games from being stuck
- **Stake Matching**: Both players must stake equally
- **Hash Verification**: Ensures players cannot change their choice after commitment

## 📊 Game States

- **Phase 1**: `PHASE-COMMITMENT` - Players submit commitments
- **Phase 2**: `PHASE-REVEAL` - Players reveal choices
- **Phase 3**: `PHASE-FINISHED` - Game complete, winner determined

## 🎓 Learning Objectives

This contract demonstrates:
- **Commitment Schemes**: How to securely commit to a choice before revealing
- **Hash Functions**: Using SHA256 for cryptographic commitments
- **Two-Phase Protocols**: Commit-then-reveal pattern
- **Timeout Mechanisms**: Handling non-responsive players
- **State Management**: Managing complex game states on-chain

## 🔗 Contract Address

Deploy to testnet and update with your contract address:
```
Contract: [YOUR_CONTRACT_ADDRESS]
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests
5. Submit a pull request

## 📄 License

This project is licensed under the MIT License.

---

**🎮 Ready to play? Create your first game and challenge a friend to an on-chain Rock-Paper-Scissors battle!**
