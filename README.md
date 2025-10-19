# Green Derivatives

A Clarity smart contract for creating and trading complex derivative instruments based on carbon credit price movements on the Stacks blockchain.

## Overview

Green Derivatives enables users to create futures and options contracts tied to carbon credit prices, providing a decentralized platform for hedging and speculation on environmental asset markets. The contract implements collateralized derivative positions with automated settlement mechanisms.

## Features

- **Multiple Derivative Types**: Support for futures, call options, and put options contracts
- **Collateralized Positions**: 150% minimum collateral ratio to ensure contract solvency
- **Oracle-Based Pricing**: Trusted oracle system for carbon credit price updates
- **Bilateral Trading**: Peer-to-peer contract creation and position taking
- **Automated Settlement**: Contract settlement at expiry based on final carbon credit prices
- **Position Management**: Track long and short positions across multiple contracts
- **Collateral Management**: Deposit and withdraw STX collateral with balance tracking
- **Price History**: On-chain historical price data for settlement verification

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity (Version 3)
- **Token Standard**: Native STX for collateral
- **Minimum Collateral Ratio**: 150%
- **Price Unit**: Micro-STX per carbon credit

## Contract Architecture

### Data Structures

**Derivative Contracts**
- Contract ID (auto-incrementing nonce)
- Creator and counterparty principals
- Contract type (future/call/put)
- Strike price and expiry block
- Collateral amount and contract size
- Settlement status and final price

**User Positions**
- Position type (long/short)
- Entry price and size
- Contract association

**Collateral Balances**
- Per-user STX balances locked in the contract

**Price History**
- Block height to price mapping for settlement

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- [Node.js](https://nodejs.org/) (v14 or higher)
- Stacks wallet for deployment

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd green-derivatives
```

2. Navigate to the contract directory:
```bash
cd green-derivatives_contract
```

3. Install dependencies:
```bash
npm install
```

4. Run tests:
```bash
clarinet test
```

5. Check contract:
```bash
clarinet check
```

## Usage Examples

### Depositing Collateral

Before creating or taking derivative positions, users must deposit STX collateral:

```clarity
(contract-call? .green-derivatives deposit-collateral u1000000)
```

### Creating a Future Contract

Create a futures contract for 100 carbon credits with a strike price of 50 micro-STX, expiring at block 1000:

```clarity
(contract-call? .green-derivatives create-derivative
  "future"      ;; contract-type
  u50           ;; strike-price
  u1000         ;; expiry-block
  u7500         ;; collateral-amount (150% of 50 * 100)
  u100)         ;; size (number of carbon credits)
```

### Taking a Position

Take the opposite side of an existing contract:

```clarity
(contract-call? .green-derivatives take-position
  u0            ;; contract-id
  u7500)        ;; collateral-amount
```

### Settling a Contract

After expiry, either party can trigger settlement:

```clarity
(contract-call? .green-derivatives settle-contract u0)
```

### Withdrawing Collateral

Withdraw available collateral after settlement:

```clarity
(contract-call? .green-derivatives withdraw-collateral u1000000)
```

### Reading Contract State

Query current carbon price:
```clarity
(contract-call? .green-derivatives get-carbon-price)
```

Get contract details:
```clarity
(contract-call? .green-derivatives get-derivative-contract u0)
```

Check user position:
```clarity
(contract-call? .green-derivatives get-user-position tx-sender u0)
```

View collateral balance:
```clarity
(contract-call? .green-derivatives get-collateral-balance tx-sender)
```

## Contract Functions Documentation

### Public Functions

#### `update-carbon-price (new-price uint)`
Updates the carbon credit price. Only callable by the designated oracle address.

**Parameters:**
- `new-price`: New carbon credit price in micro-STX

**Returns:** `(response uint uint)`

**Access:** Oracle only

---

#### `set-oracle (new-oracle principal)`
Sets a new oracle address for price updates.

**Parameters:**
- `new-oracle`: Principal address of the new oracle

**Returns:** `(response bool uint)`

**Access:** Contract owner only

---

#### `deposit-collateral (amount uint)`
Deposits STX collateral into the contract.

**Parameters:**
- `amount`: Amount of STX to deposit (in micro-STX)

**Returns:** `(response uint uint)` - New balance

**Access:** Public

---

#### `withdraw-collateral (amount uint)`
Withdraws available STX collateral from the contract.

**Parameters:**
- `amount`: Amount of STX to withdraw (in micro-STX)

**Returns:** `(response uint uint)` - Remaining balance

**Access:** Public

---

#### `create-derivative (contract-type strike-price expiry-block collateral-amount size)`
Creates a new derivative contract.

**Parameters:**
- `contract-type`: Type of derivative ("future", "call", or "put")
- `strike-price`: Strike price in micro-STX per carbon credit
- `expiry-block`: Block height when contract expires
- `collateral-amount`: Amount of collateral to lock
- `size`: Number of carbon credits in the contract

**Returns:** `(response uint uint)` - Contract ID

**Access:** Public

**Requirements:**
- Strike price must be greater than 0
- Expiry block must be in the future
- Collateral must meet 150% minimum ratio
- User must have sufficient collateral balance

---

#### `take-position (contract-id collateral-amount)`
Takes the counterparty position on an existing contract.

**Parameters:**
- `contract-id`: ID of the contract to enter
- `collateral-amount`: Amount of collateral to lock

**Returns:** `(response bool uint)`

**Access:** Public

**Requirements:**
- Contract must not already have a counterparty
- Collateral must meet 150% minimum ratio
- Contract must not be expired
- User must have sufficient collateral balance

---

#### `settle-contract (contract-id)`
Settles a derivative contract at or after expiry.

**Parameters:**
- `contract-id`: ID of the contract to settle

**Returns:** `(response bool uint)`

**Access:** Public

**Requirements:**
- Current block must be at or after expiry block
- Contract must not already be settled

**Settlement Logic:**
- For futures: Payouts based on price difference from strike
- Long position profits when settlement price > strike price
- Short position profits when settlement price <= strike price
- Maximum payout is capped at total collateral
- If no counterparty exists, collateral returned to creator

---

### Read-Only Functions

#### `get-carbon-price ()`
Returns the current carbon credit price.

**Returns:** `(response uint uint)`

---

#### `get-derivative-contract (contract-id)`
Retrieves full details of a derivative contract.

**Parameters:**
- `contract-id`: Contract ID to query

**Returns:** `(response (optional contract-data) uint)`

---

#### `get-user-position (user contract-id)`
Retrieves a user's position in a specific contract.

**Parameters:**
- `user`: Principal address of the user
- `contract-id`: Contract ID to query

**Returns:** `(response (optional position-data) uint)`

---

#### `get-collateral-balance (user)`
Returns a user's available collateral balance.

**Parameters:**
- `user`: Principal address of the user

**Returns:** `(response uint uint)`

---

#### `get-historical-price (block-height-value)`
Retrieves the carbon credit price at a specific block height.

**Parameters:**
- `block-height-value`: Block height to query

**Returns:** `(response (optional uint) uint)`

---

#### `calculate-required-collateral (strike-price size)`
Calculates the minimum required collateral for a contract.

**Parameters:**
- `strike-price`: Strike price in micro-STX
- `size`: Number of carbon credits

**Returns:** `(response uint uint)`

**Formula:** `(strike-price * size * 150) / 100`

---

#### `get-contract-nonce ()`
Returns the next contract ID to be assigned.

**Returns:** `(response uint uint)`

---

## Deployment Guide

### Local Development (Devnet)

1. Start Clarinet console:
```bash
clarinet console
```

2. Deploy the contract:
```clarity
(contract-call? .green-derivatives deposit-collateral u1000000)
```

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

3. Set the oracle address:
```bash
clarinet contract-call green-derivatives set-oracle <oracle-address> --testnet
```

### Mainnet Deployment

1. Review and test thoroughly on testnet

2. Configure mainnet settings in `settings/Mainnet.toml`

3. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

4. Initialize oracle and verify deployment:
```bash
# Set production oracle
clarinet contract-call green-derivatives set-oracle <production-oracle-address> --mainnet

# Verify contract deployment
clarinet contract-call green-derivatives get-contract-nonce --mainnet
```

## Security Notes

### Critical Considerations

1. **Oracle Trust**: The contract relies on a single oracle address for price updates. The oracle has significant power and must be secured properly. Consider implementing:
   - Multi-signature oracle governance
   - Price deviation limits
   - Time-weighted average pricing
   - Multiple oracle sources with median calculations

2. **Collateral Requirements**: The 150% collateral ratio provides a buffer against price volatility, but extreme market movements could still result in undercollateralized positions.

3. **Settlement Timing**: Settlement can only occur at or after the expiry block. Users must actively call `settle-contract` - there is no automatic execution.

4. **Front-Running Risk**: Price updates and settlement transactions may be subject to front-running. Consider implementing:
   - Commit-reveal schemes
   - Time delays between price updates and settlements
   - Maximum slippage protections

5. **Integer Arithmetic**: All calculations use integer arithmetic which may result in rounding errors. The contract uses micro-STX units to minimize precision loss.

6. **Contract Immutability**: Once deployed, the contract cannot be upgraded. Thoroughly test all functionality before mainnet deployment.

### Recommended Security Practices

- **Audit**: Obtain a professional security audit before mainnet deployment
- **Testing**: Implement comprehensive unit and integration tests
- **Gradual Rollout**: Start with limited contract sizes and gradually increase limits
- **Monitoring**: Monitor oracle behavior and contract activity
- **Circuit Breakers**: Consider implementing emergency pause functionality in future versions
- **Documentation**: Keep detailed records of all deployments and oracle address changes

### Known Limitations

- Options contract settlement logic is not fully implemented (placeholder exists)
- No mechanism to cancel or modify contracts before expiry
- Single oracle design creates central point of failure
- No liquidation mechanism for undercollateralized positions
- Settlement payouts are capped at total collateral, which may not fully cover large price movements

## Error Codes

- `u100`: Owner-only function called by non-owner
- `u101`: Contract or data not found
- `u102`: Invalid amount (must be greater than 0)
- `u103`: Insufficient collateral
- `u104`: Contract has expired
- `u105`: Contract has not yet expired
- `u106`: Contract already settled
- `u107`: Unauthorized access
- `u108`: Invalid strike price
- `u109`: Invalid expiry (must be in the future)

## License

This project is provided as-is for educational and development purposes. Review all code thoroughly and obtain proper audits before production use.

## Contributing

Contributions are welcome. Please ensure:
- All tests pass
- Code follows Clarity best practices
- Security implications are documented
- Changes are backwards compatible where possible

## Support

For questions or issues, please open an issue in the repository.
