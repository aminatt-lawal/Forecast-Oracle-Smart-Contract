# Forecast Oracle Smart Contract

A decentralized prediction market platform built on Stacks blockchain that enables users to create and participate in outcome-based forecasting markets.

## Overview

The Forecast Oracle smart contract allows users to stake STX tokens on one of four possible outcomes for any prediction market. When the market resolves, winners proportionally share the total pool based on their stake amounts, minus a 2% platform fee.

## Key Features

- **Create Prediction Markets**: Anyone can create a prediction market with a custom query and duration
- **Four Outcome Options**: Each oracle supports up to 4 possible outcomes
- **Proportional Rewards**: Winners receive rewards proportional to their stake in the winning pool
- **Platform Fees**: 2% fee on total pool, collected upon resolution
- **Time-Locked Markets**: Markets have defined start and end blocks
- **Admin Resolution**: Contract admin closes and finalizes markets with the winning outcome

## Constants & Limits

- **Minimum Stake**: 1 STX (1,000,000 microSTX)
- **Minimum Duration**: 144 blocks (~1 day)
- **Maximum Duration**: 52,560 blocks (~1 year)
- **Platform Fee**: 2% of total pool

## Core Functions

### Public Functions

#### `create-oracle`
```clarity
(create-oracle (query (string-ascii 256)) (timeframe-blocks uint))
```
Creates a new prediction market with a description and duration in blocks.

**Parameters:**
- `query`: Market question/description (max 256 characters)
- `timeframe-blocks`: Duration in blocks (144 - 52,560)

**Returns:** Oracle ID (uint)

---

#### `place-stake`
```clarity
(place-stake (oracle-id uint) (choice uint) (stake uint))
```
Place a stake on one of four possible outcomes.

**Parameters:**
- `oracle-id`: ID of the oracle
- `choice`: Outcome choice (1-4)
- `stake`: Amount in microSTX (minimum 1 STX)

**Restrictions:**
- Each user can only stake once per oracle
- Market must be open and before deadline
- Minimum stake of 1 STX required

---

#### `close-oracle`
```clarity
(close-oracle (oracle-id uint))
```
Closes an oracle after its deadline has passed. **Admin only.**

**Requirements:**
- Current block height > deadline-block
- Market status must be "open"

---

#### `finalize-oracle`
```clarity
(finalize-oracle (oracle-id uint) (victor-choice uint))
```
Finalizes the oracle with the winning outcome. **Admin only.**

**Parameters:**
- `oracle-id`: ID of the oracle
- `victor-choice`: Winning outcome (1-4)

**Requirements:**
- Market must be closed
- Not already finalized

---

#### `claim-payout`
```clarity
(claim-payout (oracle-id uint))
```
Allows winners to claim their proportional share of the pool.

**Calculation:**
```
user_payout = (user_stake / winning_pool) × (total_pool - fees)
```

**Requirements:**
- Oracle must be finalized
- User must have staked on winning outcome
- Cannot claim twice

---

#### `withdraw-service-fees`
```clarity
(withdraw-service-fees)
```
Withdraws accumulated platform fees. **Admin only.**

### Read-Only Functions

#### `get-oracle`
Returns full oracle details including pools, status, and resolution.

#### `get-stake`
Returns stake details for a specific user and oracle.

#### `get-choice-pool`
Returns the total staked amount for a specific outcome choice.

#### `calculate-potential-payout`
Calculates potential payout for a user if their choice wins.

#### `get-oracle-counter`
Returns the total number of oracles created.

#### `get-service-fee-reserve`
Returns accumulated platform fees available for withdrawal.

## Market Lifecycle

1. **Creation**: User creates oracle with query and duration
2. **Open**: Users place stakes on outcomes (1-4)
3. **Closed**: Admin closes oracle after deadline passes
4. **Resolved**: Admin finalizes with winning outcome
5. **Claim**: Winners claim proportional payouts

## Market States

- `"open"`: Accepting stakes
- `"closed"`: No longer accepting stakes, awaiting resolution
- `"resolved"`: Finalized with winning outcome

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-admin-only | Action requires admin privileges |
| u101 | err-not-found | Oracle or stake not found |
| u102 | err-already-exists | Resource already exists |
| u103 | err-invalid-choice | Choice must be 1-4 |
| u104 | err-oracle-closed | Oracle is closed |
| u105 | err-oracle-not-closed | Oracle must be closed first |
| u106 | err-already-finalized | Oracle already resolved |
| u107 | err-insufficient-stake | Stake below minimum |
| u108 | err-already-staked | User already staked |
| u109 | err-no-payout | No payout available |
| u110 | err-already-withdrawn | Payout already claimed |
| u111 | err-invalid-timeframe | Duration out of bounds |
| u112 | err-invalid-query | Query cannot be empty |

## Example Usage

```clarity
;; Create a prediction market
(contract-call? .forecast-oracle create-oracle 
  "Will it rain tomorrow?" 
  u1000) ;; ~7 days

;; Place a stake on outcome 1
(contract-call? .forecast-oracle place-stake 
  u1 ;; oracle-id
  u1 ;; choice
  u5000000) ;; 5 STX

;; Admin closes market after deadline
(contract-call? .forecast-oracle close-oracle u1)

;; Admin resolves with winning outcome
(contract-call? .forecast-oracle finalize-oracle u1 u1)

;; Winners claim payouts
(contract-call? .forecast-oracle claim-payout u1)
```

## Security Considerations

- Only one stake per user per oracle
- Admin control required for closing and resolving markets
- STX tokens held in contract until resolution
- 2% fee automatically deducted from total pool
- No partial claims - full payout or nothing

