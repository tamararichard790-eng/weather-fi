
A decentralized risk-sharing system for climate shocks that allows farmers to pool resources and protect against weather-related losses.

## Overview

WeatherFi is a smart contract system built on Stacks that enables farmers to:
- Join weather insurance pools by contributing STX tokens
- Share risk across multiple farmers in different geographic regions
- Receive automatic payouts when severe weather events occur in their area
- Benefit from collective risk management and reduced individual exposure

## How It Works

### 1. Pool Formation
- Farmers contribute STX tokens to join regional weather pools
- Each pool covers specific geographic areas and weather types
- Minimum contribution amounts ensure pool sustainability
- Pool periods run for defined seasons (e.g., growing seasons)

### 2. Risk Assessment
- Each farmer specifies their location and crop type when joining
- Weather oracle provides real-time weather data and event triggers
- Payouts are calculated based on severity and location of weather events
- Multiple farmers can be affected by the same weather event

### 3. Payout Distribution
- When severe weather events occur, affected farmers can claim compensation
- Payouts are proportional to contribution amounts and damage severity
- Claims must be submitted within specific time windows
- Remaining pool funds roll over to next season or are returned to contributors

## Smart Contracts

### weather-pool.clar
The main contract that manages:
- Farmer registration and contributions
- Pool lifecycle management
- Payout calculations and distributions
- Pool statistics and reporting

### weather-oracle.clar  
The oracle contract that handles:
- Weather data reporting from trusted sources
- Event validation and verification
- Trigger conditions for automatic payouts
- Historical weather event tracking

## Key Features

- **Decentralized Risk Sharing**: No central authority controls the pools
- **Transparent Operations**: All transactions and decisions are on-chain
- **Automatic Payouts**: Weather events trigger immediate compensation
- **Geographic Diversity**: Pools can span multiple regions for better risk distribution
- **Flexible Contributions**: Farmers can contribute based on their risk tolerance

## Contract Functions

### Weather Pool Contract
- `join-pool`: Join a weather pool with STX contribution
- `submit-claim`: Submit a claim for weather damage
- `process-payout`: Process approved payouts to affected farmers
- `get-pool-info`: View pool statistics and member information
- `withdraw-contribution`: Withdraw from pool (with restrictions)

### Weather Oracle Contract
- `report-weather-event`: Submit weather data from trusted sources
- `validate-event`: Confirm weather events meet trigger conditions  
- `get-weather-history`: Retrieve historical weather data
- `update-oracle-source`: Manage trusted weather data providers

## Getting Started

1. Clone this repository
2. Install Clarinet: `npm install -g @hirosystems/clarinet-cli`
3. Run `clarinet check` to validate contracts
4. Deploy to testnet for testing
5. Use Clarinet console for local development and testing

## Testing

Run the test suite:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## Security Considerations

- Pool funds are held in secure contract escrow
- Multi-signature requirements for oracle updates
- Time-locked withdrawals to prevent panic exits
- Maximum payout limits to prevent pool depletion
- Geographic and temporal restrictions on claims

## Contributing

This project welcomes contributions from the farming and DeFi communities. Please ensure all contracts pass `clarinet check` before submitting pull requests.

## License

MIT License - see LICENSE file for details.