# Timesafe

A Clarity smart contract for time-locked STX deposits with transferable ownership rights and flexible unlock mechanisms.

## Overview

Timesafe enables users to lock STX tokens until a specified block height, with the ability to transfer lock ownership, designate beneficiaries, and optionally unlock early with configurable penalties. The contract provides granular control over locked funds while maintaining security and transparency.

## Core Features

### Lock Management
- Create time-locked STX deposits with customizable unlock heights
- Claim locked funds after the unlock height is reached
- Extend lock duration for existing locks
- Track all user locks via indexed mapping

### Transfer Rights
- Transfer lock ownership to other principals
- Set beneficiaries who can claim locked funds
- Maintain ownership history through user lock indices

### Early Unlock Mechanism
- Optional early unlock functionality with penalty fees
- Configurable penalty rates (in basis points)
- Custom penalties per individual lock
- Global default penalty rate managed by contract owner

### Administrative Controls
- Enable or disable early unlock globally
- Set default penalty rates (max 50%)
- Emergency withdrawal function for contract owner
- Total locked amount tracking

## Contract Functions

### Public Functions

#### create-lock
```clarity
(define-public (create-lock (amount uint) (unlock-height uint)))
```
Creates a new lock with the specified amount and unlock height.

Parameters:
- `amount`: Amount of STX to lock (must be greater than 0)
- `unlock-height`: Block height when funds can be claimed (must be in the future)

Returns: Lock ID (uint)

Errors:
- `ERR-INVALID-AMOUNT`: Amount is zero
- `ERR-INVALID-UNLOCK-HEIGHT`: Unlock height is not in the future

#### claim-lock
```clarity
(define-public (claim-lock (lock-id uint)))
```
Claims unlocked funds. Can be called by the lock owner or designated beneficiary.

Parameters:
- `lock-id`: ID of the lock to claim

Returns: Boolean success indicator

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Caller is not the owner or beneficiary
- `ERR-ALREADY-CLAIMED`: Lock has already been claimed
- `ERR-STILL-LOCKED`: Current block height is before unlock height

#### early-unlock
```clarity
(define-public (early-unlock (lock-id uint)))
```
Unlocks funds before the unlock height with a penalty deduction.

Parameters:
- `lock-id`: ID of the lock to unlock early

Returns: Amount returned after penalty (uint)

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Early unlock is disabled or caller is not the owner
- `ERR-ALREADY-CLAIMED`: Lock has already been claimed

Notes:
- Penalty is sent to contract owner
- Net amount (after penalty) is returned to lock owner

#### transfer-lock
```clarity
(define-public (transfer-lock (lock-id uint) (new-owner principal)))
```
Transfers lock ownership to a new principal.

Parameters:
- `lock-id`: ID of the lock to transfer
- `new-owner`: Principal to receive lock ownership

Returns: Boolean success indicator

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Caller is not the lock owner
- `ERR-ALREADY-CLAIMED`: Lock has already been claimed
- `ERR-INVALID-RECIPIENT`: New owner is the contract owner

#### set-beneficiary
```clarity
(define-public (set-beneficiary (lock-id uint) (beneficiary principal)))
```
Designates a beneficiary who can claim the lock.

Parameters:
- `lock-id`: ID of the lock
- `beneficiary`: Principal who can claim the lock

Returns: Boolean success indicator

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Caller is not the lock owner
- `ERR-ALREADY-CLAIMED`: Lock has already been claimed
- `ERR-INVALID-RECIPIENT`: Beneficiary is the contract owner

#### extend-lock
```clarity
(define-public (extend-lock (lock-id uint) (new-unlock-height uint)))
```
Extends the unlock height of an existing lock.

Parameters:
- `lock-id`: ID of the lock to extend
- `new-unlock-height`: New unlock height (must be greater than current)

Returns: Boolean success indicator

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Caller is not the lock owner
- `ERR-ALREADY-CLAIMED`: Lock has already been claimed
- `ERR-INVALID-UNLOCK-HEIGHT`: New height is not greater than current unlock height

#### set-custom-penalty
```clarity
(define-public (set-custom-penalty (lock-id uint) (penalty-bps uint)))
```
Sets a custom early unlock penalty for a specific lock.

Parameters:
- `lock-id`: ID of the lock
- `penalty-bps`: Penalty rate in basis points (max 5000 = 50%)

Returns: Boolean success indicator

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Caller is not the lock owner
- `ERR-PENALTY-TOO-HIGH`: Penalty exceeds 50%

### Administrative Functions

#### set-early-unlock-enabled
```clarity
(define-public (set-early-unlock-enabled (enabled bool)))
```
Enables or disables early unlock functionality globally.

Parameters:
- `enabled`: Boolean flag to enable/disable early unlock

Returns: Boolean success indicator

Errors:
- `ERR-NOT-AUTHORIZED`: Caller is not the contract owner

#### set-default-penalty
```clarity
(define-public (set-default-penalty (penalty-bps uint)))
```
Sets the default penalty rate for early unlocks.

Parameters:
- `penalty-bps`: Default penalty in basis points (max 5000 = 50%)

Returns: Boolean success indicator

Errors:
- `ERR-NOT-AUTHORIZED`: Caller is not the contract owner
- `ERR-PENALTY-TOO-HIGH`: Penalty exceeds 50%

#### emergency-withdraw
```clarity
(define-public (emergency-withdraw (lock-id uint)))
```
Emergency function allowing contract owner to withdraw locked funds to the original owner.

Parameters:
- `lock-id`: ID of the lock to withdraw

Returns: Boolean success indicator

Errors:
- `ERR-LOCK-NOT-FOUND`: Lock ID does not exist
- `ERR-NOT-AUTHORIZED`: Caller is not the contract owner
- `ERR-ALREADY-CLAIMED`: Lock has already been claimed

### Read-Only Functions

#### get-lock
```clarity
(define-read-only (get-lock (lock-id uint)))
```
Retrieves lock details.

Returns:
```clarity
{
  owner: principal,
  amount: uint,
  unlock-height: uint,
  claimed: bool,
  created-at: uint
}
```

#### get-user-locks
```clarity
(define-read-only (get-user-locks (user principal)))
```
Returns list of lock IDs owned by a user (max 200 locks).

#### get-lock-beneficiary
```clarity
(define-read-only (get-lock-beneficiary (lock-id uint)))
```
Returns the designated beneficiary for a lock, if set.

#### get-total-locked
```clarity
(define-read-only (get-total-locked))
```
Returns the total amount of STX currently locked in the contract.

#### is-lock-unlocked
```clarity
(define-read-only (is-lock-unlocked (lock-id uint)))
```
Checks if a lock has reached its unlock height.

#### get-penalty-amount
```clarity
(define-read-only (get-penalty-amount (lock-id uint)))
```
Calculates the penalty amount for early unlock of a specific lock.

#### get-early-unlock-status
```clarity
(define-read-only (get-early-unlock-status))
```
Returns whether early unlock is currently enabled.

#### get-default-penalty
```clarity
(define-read-only (get-default-penalty))
```
Returns the current default penalty rate in basis points.

#### get-current-block-height
```clarity
(define-read-only (get-current-block-height))
```
Returns the current Stacks block height.