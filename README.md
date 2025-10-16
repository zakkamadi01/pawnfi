
## Overview

PawnFi is a decentralized digital pawnshop built on the Stacks blockchain using Clarity smart contracts. The system enables users to obtain loans by using digital tokens as collateral, with automatic liquidation mechanisms and loan redemption capabilities.

## System Architecture

The PawnFi system consists of two main smart contracts:

1. **PawnShop Contract (`pawnshop.clar`)** - Core lending logic
2. **Collateral Token Contract (`collateral-token.clar`)** - Token used as collateral

## How It Works

### Loan Process

1. **Deposit Collateral**: Users deposit tokens as collateral
2. **Receive Loan**: System issues STX loan based on collateral value
3. **Loan Terms**: Each loan has a duration and interest rate
4. **Redemption**: Users can repay loan + interest to reclaim collateral
5. **Liquidation**: Unpaid loans result in collateral forfeiture

### Key Features

- **Collateralized Lending**: Secure loans backed by token collateral
- **Interest Calculation**: Time-based interest on outstanding loans
- **Automatic Liquidation**: Overdue loans trigger collateral seizure
- **Flexible Terms**: Configurable loan duration and rates
- **Transparent Records**: All transactions recorded on-chain

## Contract Functions

### PawnShop Contract

#### Public Functions
- `create-loan` - Create new loan with collateral
- `repay-loan` - Repay loan and reclaim collateral
- `liquidate-loan` - Liquidate overdue loans
- `claim-liquidated-collateral` - Owner claims liquidated assets

#### Read-Only Functions
- `get-loan` - View loan details
- `get-loan-status` - Check loan status
- `calculate-repayment-amount` - Calculate total repayment
- `get-total-loans` - View total loan count

### Collateral Token Contract

#### Public Functions
- `transfer` - Transfer tokens
- `mint` - Issue new tokens (owner only)
- `burn` - Burn tokens

#### Read-Only Functions
- `get-balance` - Check token balance
- `get-total-supply` - View total token supply
- `get-token-uri` - Get token metadata

## Loan Parameters

- **Collateral Ratio**: 150% (must deposit 1.5x loan value in tokens)
- **Interest Rate**: 10% annually
- **Default Loan Duration**: 30 days (432,000 blocks)
- **Minimum Loan**: 1 STX
- **Maximum Loan**: 1,000 STX

## Security Features

- **Ownership Controls**: Critical functions restricted to contract owner
- **Collateral Safety**: Tokens held securely until loan completion
- **Liquidation Protection**: Automatic liquidation prevents bad debt
- **Input Validation**: All parameters validated before execution

## Usage Examples

### Creating a Loan
```clarity
;; User deposits 150 collateral tokens for 100 STX loan
(contract-call? .pawnshop create-loan u100000000 u150000000 u432000)
```

### Repaying a Loan
```clarity
;; Repay loan ID 1 with calculated interest
(contract-call? .pawnshop repay-loan u1)
```

### Checking Loan Status
```clarity
;; View details of loan ID 1
(contract-call? .pawnshop get-loan u1)
```

## Development Setup

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Installation
```bash
# Clone and setup
cd pawnfi
clarinet check
clarinet test
```

### Testing
```bash
# Run all tests
clarinet test

# Check contract syntax
clarinet check
```

## Project Structure

```
pawnfi/
├── contracts/
│   ├── pawnshop.clar          # Main pawnshop contract
│   └── collateral-token.clar  # Collateral token contract
├── tests/
│   ├── pawnshop_test.ts       # Pawnshop contract tests
│   └── collateral-token_test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml              # Project configuration
├── package.json               # Node.js dependencies
└── README.md                  # This file
```

## Smart Contract Addresses

### Development (Devnet)
- PawnShop: `ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.pawnshop`
- Collateral Token: `ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.collateral-token`

## Risk Considerations

- **Smart Contract Risk**: Code bugs could lead to fund loss
- **Liquidation Risk**: Collateral may be seized if loan not repaid
- **Interest Rate Risk**: Fixed rates may not reflect market conditions
- **Blockchain Risk**: Network issues could affect loan operations

## Future Enhancements

- Dynamic interest rates based on market conditions
- Multiple collateral token support
- Loan extensions and modifications
- Oracle integration for price feeds
- Governance token for protocol decisions

## License

MIT License - see LICENSE file for details

## Contributing

Contributions welcome! Please read CONTRIBUTING.md for guidelines.

## Support

For questions or issues, please open a GitHub issue or contact the development team.