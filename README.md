# Blockchain-Based Agricultural Marketplace

## Overview

A decentralized marketplace connecting farmers directly with consumers built on the Stacks blockchain using Clarity smart contracts. This platform eliminates intermediaries, ensures fair pricing, and provides transparent farm-to-table traceability.

## System Architecture

The platform consists of two main smart contracts:

### 1. Produce Registry Contract (`produce-registry`)
- **Purpose**: Smart contract to list and verify farm produce
- **Features**:
  - Farm produce registration with origin verification
  - Quality certification and grading system
  - Harvest tracking and inventory management
  - Seasonal availability scheduling

### 2. Trade Contract (`trade-contract`)
- **Purpose**: Smart contract for direct farmer-to-consumer sales and settlements
- **Features**:
  - Secure escrow for agricultural transactions
  - Quality-based pricing and payment releases
  - Delivery confirmation and dispute resolution
  - Farmer reputation and consumer rating system

## Key Features

- **Direct Farm-to-Consumer Trading**: Eliminate middlemen and ensure fair pricing
- **Provenance Tracking**: Complete transparency from farm to table
- **Quality Assurance**: Built-in quality verification and certification
- **Automated Settlements**: Smart contract-based payment processing
- **Seasonal Market Intelligence**: Real-time pricing and availability data

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contracts**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet test suite

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

1. Clone the repository:
```bash
git clone https://github.com/oluchiakpu/blockchain-based-agri-marketplace.git
cd blockchain-based-agri-marketplace
```

2. Install dependencies:
```bash
npm install
```

3. Check contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Smart Contract Functions

### Produce Registry Contract
- `register-produce`: Register new farm produce listings
- `update-inventory`: Update available quantities
- `certify-quality`: Add quality certifications
- `set-seasonal-availability`: Manage seasonal availability
- `get-produce-info`: Retrieve produce details
- `verify-origin`: Verify farm origin authenticity

### Trade Contract
- `create-order`: Initiate purchase orders with escrow
- `accept-order`: Farmers accept consumer orders
- `confirm-delivery`: Confirm successful delivery
- `release-payment`: Release escrowed funds
- `dispute-order`: Handle quality or delivery disputes
- `rate-transaction`: Rate farmers and consumers

## Usage Examples

### Registering Farm Produce
```clarity
(contract-call? .produce-registry register-produce 
  {
    name: "Organic Tomatoes",
    category: "Vegetables",
    farm-id: "FARM001",
    quantity: u1000,
    unit: "kg",
    price-per-unit: u500000000,
    harvest-date: u20240615,
    certification: "USDA Organic"
  }
)
```

### Creating a Purchase Order
```clarity
(contract-call? .trade-contract create-order 
  produce-id
  quantity
  total-amount
  delivery-address
  delivery-date
)
```

## Marketplace Categories

- **Vegetables**: Fresh seasonal vegetables
- **Fruits**: Tree fruits and berries
- **Grains**: Wheat, rice, corn, and specialty grains
- **Dairy**: Farm-fresh milk and cheese products
- **Meat**: Grass-fed beef, free-range poultry
- **Specialty**: Organic, heirloom, and exotic varieties

## Quality Standards

- **Organic Certification**: USDA and equivalent standards
- **Freshness Guarantee**: Harvest date verification
- **Quality Grades**: Premium, Standard, Economy grades
- **Testing**: Pesticide and contamination testing
- **Packaging**: Food-safe packaging requirements

## Payment & Pricing

- **Dynamic Pricing**: Market-driven price discovery
- **Quality Premiums**: Higher prices for certified organic
- **Seasonal Adjustments**: Price variations by season
- **Bulk Discounts**: Incentives for large orders
- **Fair Trade**: Guaranteed minimum prices for farmers

## Delivery & Logistics

- **Local Networks**: Integration with local delivery services
- **Pickup Options**: On-farm pickup arrangements
- **Shipping**: Cold-chain shipping for perishables
- **Tracking**: Real-time delivery tracking
- **Insurance**: Delivery protection and compensation

## Security Considerations

- **Farm Verification**: Multi-factor authentication for farmers
- **Escrow Protection**: Funds held until delivery confirmation
- **Quality Disputes**: Evidence-based dispute resolution
- **Data Integrity**: Immutable record of all transactions
- **Privacy**: Selective disclosure of sensitive farm data

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests to ensure everything works
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions or support, please open an issue on GitHub.

## Roadmap

- [ ] Integration with IoT sensors for real-time farm data
- [ ] Mobile app for farmers and consumers
- [ ] Cold storage and logistics partnerships
- [ ] Integration with agricultural insurance
- [ ] Carbon footprint tracking and credits
- [ ] Multi-language support for global markets

## Impact Goals

- **Economic**: Increase farmer income by 20-30%
- **Environmental**: Reduce food miles and waste
- **Social**: Strengthen local food systems
- **Transparency**: Complete farm-to-table traceability
- **Access**: Connect urban consumers with rural farmers

---

*Building a more sustainable and equitable food system through blockchain technology* 🌱