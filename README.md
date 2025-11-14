# 🏦 On-chain Reputation Lending Pool

A decentralized lending protocol that sizes credit lines based on on-chain repayment history and reputation score aggregation.

## 🚀 Features

- **📊 Reputation-Based Credit Scoring**: Credit lines determined by on-chain repayment history
- **💰 Dynamic Interest Rates**: Lower rates for users with better reputation scores
- **🔄 Automatic Score Updates**: Reputation scores update with each loan repayment
- **⚡ Instant Loans**: Get loans instantly based on your reputation score
- **🛡️ Liquidation Protection**: Overdue loans are automatically liquidated

## 📋 Core Functions

### 💳 For Lenders

- `deposit(amount)` - Add STX to the lending pool
- `withdraw(amount)` - Withdraw STX from pool (owner only)
- `get-pool-balance()` - Check total pool balance

### 🏠 For Borrowers

- `request-loan(amount)` - Request a loan based on your credit limit
- `repay-loan(loan-id)` - Repay loan with interest
- `calculate-credit-limit(user)` - Check your maximum borrowing capacity
- `get-user-reputation(user)` - View reputation score and history

### 📈 Reputation System

- **Score Range**: 0-100 based on repayment history
- **Credit Multiplier**: Higher scores = higher credit limits
- **Interest Rates**: 3-7% based on reputation score
- **Score Factors**: 
  - Successful loan completions
  - On-time repayment ratio
  - Total repayment amount

## 🔧 Usage Examples

### Deploy and Setup
```bash
# Deploy the contract
clarinet deploy

# Deposit STX to the pool
(contract-call? .On-chain-Reputation-Lending-Pool deposit u1000000)
```

### Request a Loan
```bash
# Check your credit limit
(contract-call? .On-chain-Reputation-Lending-Pool calculate-credit-limit tx-sender)

# Request a loan
(contract-call? .On-chain-Reputation-Lending-Pool request-loan u500000)
```

### Repay Loan
```bash
# Repay loan with ID 1
(contract-call? .On-chain-Reputation-Lending-Pool repay-loan u1)
```

### Check Reputation
```bash
# View your reputation score
(contract-call? .On-chain-Reputation-Lending-Pool get-user-reputation tx-sender)
```

## 🏗️ Contract Architecture

### Data Structures

- **user-reputation**: Tracks user's lending history and score
- **active-loans**: Stores all loan details
- **user-loans**: Maps users to their loan IDs

### Key Parameters

- **Base Interest Rate**: 5%
- **Loan Duration**: 1000 blocks (~7 days)
- **Max Credit Multiplier**: 5x base credit
- **Reputation Score Range**: 0-100

### Interest Rate Tiers
- Score 80+: 3%
- Score 60-79: 4%
- Score 40-59: 5%
- Score <40: 7%

## 🛠️ Development

### Prerequisites
- Clarinet CLI
- Node.js
- Stacks wallet

### Testing
```bash
clarinet test
```

### Local Development
```bash
clarinet integrate
```

## 🔒 Security Features

- **Owner-only withdrawals** from the lending pool
- **Automatic liquidation** of overdue loans
- **Credit limit enforcement** based on reputation
- **Interest rate validation** before loan creation

## 📊 Reputation Scoring Algorithm

```
Reputation Score = (Success Rate + Repayment Ratio) / 2

Success Rate = (Successful Loans / Total Loans) * 100
Repayment Ratio = (Total Repaid / Total Borrowed) * 100
```

## 🎯 Future Enhancements

- Cross-chain reputation aggregation
- Governance token for protocol decisions
- Staking rewards for lenders
- Insurance fund for defaults
- Mobile app integration

## 📄 License

MIT License - Build the future of decentralized lending! 🚀
