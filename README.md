# Digital Library System - Sui Move Final Project

A complete decentralized digital library system built on the Sui blockchain using Move programming language.

## Project Overview

This project implements a fully functional digital library where:
- Users can create Book NFTs with unique metadata
- Books can be rented for specified periods
- Late fees are automatically calculated for overdue returns
- Admins can manage library inventory
- All operations are tracked with events

## Architecture

### Core Components

1. **Book NFT**: Digital representation of a book with metadata
2. **Library**: Shared object tracking all books in the system
3. **Rental System**: Receipt-based rental tracking with timestamps
4. **Admin System**: Permission-based administrative controls

### Key Features

  Complete NFT implementation with Display object  
  Rental system with time-based pricing  
  Automated late fee calculation  
  Event emission for all major actions  
  Comprehensive error handling  
  12 comprehensive tests with 100% pass rate  
  Admin capabilities for library management  

## Requirements Met

### Code Structure & Quality
- Well-organized with clear sections (Errors, Constants, Events, Structs, Functions)
- Descriptive naming conventions throughout
- Helper functions to avoid duplication
- Proper Move abilities (key, store, drop, copy)
- Clean formatting and consistent indentation

### Error Handling
Custom error constants:
- `EBookNotAvailable` - Book is already rented
- `ENotBookOwner` - Invalid book ownership
- `EInsufficientPayment` - Payment below required amount
- `EBookAlreadyReturned` - Rental already processed
- `ERentalPeriodNotEnded` - Early return attempt
- `EInvalidRentalPeriod` - Invalid rental duration
- `EUnauthorized` - Permission denied

### Events
- `BookCreated` - New book added to library
- `BookRented` - Book rental initiated
- `BookReturned` - Book returned with late fee info
- `BookUnavailable` - Book marked unavailable

### One Time Witness (OTW) Pattern
- `LIBRARY` struct with drop ability
- Used in `init()` to claim Publisher
- Display object configured for Book NFTs
- Publisher transferred to deployer

### Getter Functions (13 total)
Book getters:
- `get_title()` - Returns book title
- `get_author()` - Returns author name
- `get_isbn()` - Returns ISBN number
- `is_available()` - Returns availability status
- `get_owner()` - Returns book owner address

Rental getters:
- `get_renter()` - Returns renter address
- `get_rental_start()` - Returns start timestamp
- `get_rental_due()` - Returns due timestamp
- `is_returned()` - Returns return status

Library getters:
- `get_total_books()` - Returns total books count
- `get_admin()` - Returns admin address

Utility:
- `calculate_late_fee()` - Calculates late fee for given days

### Testing
1. `test_create_book_success` - Book creation
2. `test_rent_book_success` - Successful rental
3. `test_return_book_on_time` - On-time return
4. `test_return_book_late` - Late return with fees
5. `test_rent_unavailable_book_fails` - Unavailable book error
6. `test_rent_insufficient_payment_fails` - Payment validation
7. `test_rent_invalid_period_too_short_fails` - Min period check
8. `test_rent_invalid_period_too_long_fails` - Max period check
9. `test_admin_mark_unavailable` - Admin functions
10. `test_getter_functions` - All getters
11. `test_multiple_books` - Library tracking
12. `test_complete_rental_cycle` - Full workflow

## How to Build and Test

### Prerequisites
```bash
# Install Sui CLI
cargo install --locked --git https://github.com/MystenLabs/sui.git --branch testnet sui
```

### Build the Project
```bash
cd digital_library_project
sui move build
```

Expected output:
```
BUILDING digital_library
```

### Run Tests
```bash
sui move test
```

Expected output:
```
Running Move unit tests
[ PASS    ] digital_library::library_tests::test_create_book_success
[ PASS    ] digital_library::library_tests::test_rent_book_success
[ PASS    ] digital_library::library_tests::test_return_book_on_time
[ PASS    ] digital_library::library_tests::test_return_book_late
[ PASS    ] digital_library::library_tests::test_rent_unavailable_book_fails
[ PASS    ] digital_library::library_tests::test_rent_insufficient_payment_fails
[ PASS    ] digital_library::library_tests::test_rent_invalid_period_too_short_fails
[ PASS    ] digital_library::library_tests::test_rent_invalid_period_too_long_fails
[ PASS    ] digital_library::library_tests::test_admin_mark_unavailable
[ PASS    ] digital_library::library_tests::test_getter_functions
[ PASS    ] digital_library::library_tests::test_multiple_books
[ PASS    ] digital_library::library_tests::test_complete_rental_cycle
Test result: OK. Total tests: 12; passed: 12; failed: 0
```

### Run Specific Test
```bash
sui move test test_create_book_success
```

## 📦 How to Deploy

### Deploy to Testnet

1. **Set up Sui wallet** (if not already done):
```bash
sui client
```

2. **Get testnet SUI** from faucet:
```bash
sui client faucet
```

3. **Publish the package**:
```bash
sui client publish --gas-budget 100000000
```

4. **Save important values** from output:
- Package ID: `0x...`
- Library Object ID: `0x...` (the shared Library object)
- AdminCap Object ID: `0x...` (your admin capability)
- Transaction Digest: `...`

### Example Transaction Output
```
Published at: 0xPACKAGE_ID
Transaction Digest: TRANSACTION_HASH
│ Created Objects:                                                                                                          │
│  ├─ ID: 0xLIBRARY_ID , Owner: Shared                                                                                     │
│  ├─ ID: 0xADMIN_CAP_ID , Owner: Account Address ( 0xYOUR_ADDRESS )                                                      │
```

## Function Reference

### Creating a Book
```bash
sui client call \
  --package <PACKAGE_ID> \
  --module library \
  --function create_book \
  --args \
    <LIBRARY_ID> \
    "The Great Gatsby" \
    "F. Scott Fitzgerald" \
    "978-0743273565" \
  --gas-budget 10000000
```

### Renting a Book
```bash
sui client call \
  --package <PACKAGE_ID> \
  --module library \
  --function rent_book \
  --args \
    <BOOK_ID> \
    <PAYMENT_COIN_ID> \
    3 \
    0x6 \
  --gas-budget 10000000
```
- `3` = rental days
- `0x6` = Clock object (immutable shared object)

### Returning a Book
```bash
sui client call \
  --package <PACKAGE_ID> \
  --module library \
  --function return_book \
  --args \
    <BOOK_ID> \
    <RENTAL_ID> \
    0x6 \
  --gas-budget 10000000
```

### Paying Late Fee
```bash
sui client call \
  --package <PACKAGE_ID> \
  --module library \
  --function pay_late_fee \
  --args \
    <BOOK_ID> \
    <PAYMENT_COIN_ID> \
    <LATE_FEE_AMOUNT> \
  --gas-budget 10000000
```

### Admin: Mark Book Unavailable
```bash
sui client call \
  --package <PACKAGE_ID> \
  --module library \
  --function mark_book_unavailable \
  --args \
    <ADMIN_CAP_ID> \
    <BOOK_ID> \
  --gas-budget 10000000
```

### Querying Book Information
```bash
sui client object <BOOK_ID>
```

## Pricing Structure

- **Rental Price**: 1 SUI per day
- **Late Fee**: 0.5 SUI per day late
- **Min Rental Period**: 1 day
- **Max Rental Period**: 30 days

### Example Costs
- 3-day rental: 3 SUI
- 7-day rental: 7 SUI
- 2 days late: 1 SUI late fee
- 5 days late: 2.5 SUI late fee

## Contract Details

### Structs

**Book**
```move
public struct Book has key, store {
    id: UID,
    title: String,
    author: String,
    isbn: String,
    is_available: bool,
    owner: address,
}
```

**Rental**
```move
public struct Rental has key, store {
    id: UID,
    book_id: ID,
    renter: address,
    rental_start: u64,
    rental_due: u64,
    is_returned: bool,
}
```

**Library**
```move
public struct Library has key {
    id: UID,
    total_books: u64,
    admin: address,
}
```

## Use Cases

1. **Digital Book NFT Marketplace**: Create and trade book NFTs
2. **Library Rental Service**: Lend digital books for passive income
3. **Educational Platform**: Share learning materials temporarily
4. **Research Access**: Controlled access to research papers

## Security Features

- Ownership verification for all operations
- Payment validation before rental
- Time-based access control
- Admin-only functions for sensitive operations
- Event logging for audit trail

## Testnet Deployments IDs

- PACKAGE_ID=0x2aa35b5c2fc97cd2fad6f9614d87415771433748729fa2e7aea7c03914d4c5ff
- LIBRARY_ID=0x1ca0490c22ff7f9c50f9361ca8cbada8145cf7535ebbc51722019f8b4a92fe8f
- ADMIN_CAP=0x221e33d9b109420add0ae98ea36b863c7b029dee74bebceaaf2afa8a4e08b38f

## Learning Resources

- [Sui Move Documentation](https://docs.sui.io/concepts/sui-move-concepts)
- [Move Book](https://move-language.github.io/move/)
- [Sui Examples](https://github.com/MystenLabs/sui/tree/main/examples)
