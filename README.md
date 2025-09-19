# Digital Art Exchange

A decentralized marketplace for trading digital artwork NFTs on the Stacks blockchain.

## Overview

The Digital Art Exchange provides a secure, transparent platform for artists to list their digital artwork NFTs and collectors to discover and purchase unique pieces. Built with enhanced security features and optimized gas efficiency.

## Features

- **Artwork Listings**: Artists can list their digital art with customizable pricing
- **Secure Transactions**: Built-in escrow system for safe trading
- **Bidding System**: Collectors can place time-limited bids on artworks
- **Artist Analytics**: Track sales performance and earnings
- **Commission Management**: Transparent fee structure (3% platform commission)

## Smart Contract Functions

### Core Functions
- `list-artwork`: List digital artwork for sale
- `purchase-artwork`: Buy artwork directly at listing price
- `place-bid`: Submit a bid with expiration time
- `accept-bid`: Accept collector bids (artist only)
- `cancel-listing`: Remove artwork from marketplace

### Read-Only Functions
- `get-artwork-listing`: Retrieve listing details
- `get-collector-bid`: View bid information
- `get-user-stats`: Check user trading statistics
- `calculate-commission`: Preview transaction fees

## Security Features

- Ownership verification before listing
- Self-transaction prevention
- Automatic escrow for bids
- Time-based bid expiration
- Admin-only fee updates with caps

## Getting Started

1. Deploy the contract to Stacks testnet/mainnet
2. Artists can list their NFTs using `list-artwork`
3. Collectors browse and purchase or bid on artworks
4. All transactions are secured through the contract's escrow system

## Fee Structure

- Platform commission: 3% (300 basis points)
- Maximum fee cap: 10% (admin configurable)
- All fees transparently calculated and displayed

## License

MIT License - See LICENSE file for details
