## Overview

This PR introduces two smart contracts that enable decentralized canal water flow management through blockchain-based governance and performance incentives.

## Changes

### Smart Contracts

**1. gate-control-governance.clar (281 lines)**
- Vote-weighted proposal system for gate operation schedules
- Emergency override mechanism for critical situations
- Voter weight management and authorization
- Proposal lifecycle: creation → voting → execution
- Time-locked execution to ensure sufficient voting period
- Administrative controls for voting parameters

**2. performance-bounties.clar (336 lines)**
- Performance-based bounty creation and management
- Real-time flow performance tracking and recording
- Efficiency-based reward distribution system
- Baseline comparison for loss reduction metrics
- Authorized recorder system for telemetry data
- Automated bounty claiming with verification

## Technical Implementation

### Key Features

**Governance System:**
- Stakeholder voting with configurable weights
- Minimum threshold requirements for proposal execution
- Proposal cancellation by owner or proposer
- Emergency authority with override capabilities
- Complete audit trail of all governance actions

**Bounty System:**
- STX-based reward pool management
- Target efficiency thresholds (0-100%)
- Evaluation periods with expiration handling
- Performance recording with authorized recorders
- Loss reduction calculation utilities
- Claim verification against actual performance

### Data Structures

- Proposals with voting deadlines and execution status
- Gate schedules with approval tracking
- Performance metrics with historical records
- Bounty claims with verification status
- Emergency overrides with audit information

## Security Features

- Role-based access control (owner, evaluator, recorder)
- Authorization checks on all state-changing operations
- STX transfer protection through contract escrow
- Proposal execution safeguards
- Emergency override logging

## Use Cases

1. **Agricultural Irrigation**: Democratic scheduling of water distribution
2. **Municipal Management**: Coordinated flow control between zones
3. **Performance Incentives**: Rewards for reducing water losses
4. **Emergency Response**: Rapid gate control during floods/droughts
5. **Telemetry Integration**: On-chain recording of flow metrics

## Testing Recommendations

- Test proposal creation with various voter weights
- Verify voting period enforcement
- Validate emergency override authorization
- Test bounty creation and claiming flow
- Verify performance recording accuracy
- Test expired bounty withdrawal
- Validate STX transfer mechanics

## Future Enhancements

- Multi-gate coordination logic
- Advanced metric aggregation
- Time-weighted performance scoring
- Reputation system for recorders
- Integration with IoT telemetry feeds

## Contract Validation

Both contracts pass Clarinet syntax validation with 0 errors. Minor warnings about unchecked data are acceptable given the authorization model.

```
✔ 2 contracts checked
```

## Deployment Notes

- Set initial voter weights for stakeholders
- Configure emergency authority principal
- Authorize trusted telemetry recorders
- Set appropriate voting periods and thresholds
- Fund bounty pool for initial incentives
