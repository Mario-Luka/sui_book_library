/// Tests for Digital Library System
/// 
/// Tests cover:
///  Successful operations
///  Failure cases with expected errors
///  Validation logic
///  Edge cases
#[test_only]
module digital_library::library_tests {
    use digital_library::library::{Self, Library, Book, Rental, AdminCap};
    use sui::test_scenario::{Self as ts, Scenario};
    use sui::clock::{Self, Clock};
    use sui::coin::{Self, Coin};
    use sui::sui::SUI;
    use std::string;

    // Test addresses
    const ADMIN: address = @0xAD;
    const USER1: address = @0x1;
    const USER2: address = @0x2;

    // Helper constants
    const RENTAL_PRICE_PER_DAY: u64 = 1_000_000_000; // 1 SUI
    const LATE_FEE_PER_DAY: u64 = 500_000_000; // 0.5 SUI
    const MS_PER_DAY: u64 = 86_400_000;


    #[test_only]
    fun setup_test(): Scenario {
        let mut scenario = ts::begin(ADMIN);
        {
            library::init_for_testing(ts::ctx(&mut scenario));
        };
        scenario
    }

    #[test_only]
    fun create_test_clock(scenario: &mut Scenario): Clock {
        clock::create_for_testing(ts::ctx(scenario))
    }

    #[test_only]
    fun mint_sui(amount: u64, ctx: &mut TxContext): Coin<SUI> {
        coin::mint_for_testing<SUI>(amount, ctx)
    }

    //  Test 1: Successful Book Creation 

    #[test]
    fun test_create_book_success() {
        let mut scenario = setup_test();
        
        // Create a book
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            
            library::create_book(
                &mut library,
                string::utf8(b"The Great Gatsby"),
                string::utf8(b"F. Scott Fitzgerald"),
                string::utf8(b"978-0743273565"),
                ts::ctx(&mut scenario)
            );

            // Verify library state
            assert!(library::get_total_books(&library) == 1, 5);
            ts::return_shared(library);
        };

        // Verify book was transferred to USER1
        ts::next_tx(&mut scenario, USER1);
        {
            let book = ts::take_from_sender<Book>(&scenario);
            
            // Verify book properties
            assert!(library::get_title(&book) == string::utf8(b"The Great Gatsby"), 0);
            assert!(library::get_author(&book) == string::utf8(b"F. Scott Fitzgerald"), 1);
            assert!(library::get_isbn(&book) == string::utf8(b"978-0743273565"), 2);
            assert!(library::is_available(&book), 3);
            assert!(library::get_owner(&book) == USER1, 4);

            ts::return_to_sender(&scenario, book);
        };

        ts::end(scenario);
    }

    //  Test 2: Successful Book Rental 

    #[test]
    fun test_rent_book_success() {
        let mut scenario = setup_test();
        let clock = create_test_clock(&mut scenario);
        
        // User1 creates a book
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        // User2 rents the book from USER1
        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment = mint_sui(3 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            let rental = library::rent_book(
                &mut book,
                payment,
                3, // 3 days
                &clock,
                ts::ctx(&mut scenario)
            );

            // Verify book is now unavailable
            assert!(!library::is_available(&book), 0);

            // Verify rental properties
            assert!(library::get_renter(&rental) == USER2, 1);
            assert!(!library::is_returned(&rental), 2);

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 3: Successful Book Return (On Time) 

    #[test]
    fun test_return_book_on_time() {
        let mut scenario = setup_test();
        let mut clock = create_test_clock(&mut scenario);
        
        // Setup: Create and rent book
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment = mint_sui(3 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            let rental = library::rent_book(
                &mut book,
                payment,
                3,
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        // Return book before due date
        clock::increment_for_testing(&mut clock, 2 * MS_PER_DAY); // 2 days later
        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let rental = ts::take_from_sender<Rental>(&scenario);

            let late_fee = library::return_book(
                &mut book,
                rental,
                &clock,
                ts::ctx(&mut scenario)
            );

            // Verify no late fee
            assert!(late_fee == 0, 0);

            // Verify book is available again
            assert!(library::is_available(&book), 1);

            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 4: Book Return with Late Fee 

    #[test]
    fun test_return_book_late() {
        let mut scenario = setup_test();
        let mut clock = create_test_clock(&mut scenario);
        
        // Setup: Create and rent book
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment = mint_sui(3 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            let rental = library::rent_book(
                &mut book,
                payment,
                3, // 3 day rental
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        // Return book 2 days late
        clock::increment_for_testing(&mut clock, 5 * MS_PER_DAY); // 5 days total
        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let rental = ts::take_from_sender<Rental>(&scenario);

            let late_fee = library::return_book(
                &mut book,
                rental,
                &clock,
                ts::ctx(&mut scenario)
            );

            // Verify late fee is charged (2 days late)
            assert!(late_fee == 2 * LATE_FEE_PER_DAY, 0);

            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 5: Failure  Rent Unavailable Book 

    #[test]
    #[expected_failure(abort_code = library::EBookNotAvailable)]
    fun test_rent_unavailable_book_fails() {
        let mut scenario = setup_test();
        let clock = create_test_clock(&mut scenario);
        
        // Create and rent book
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment1 = mint_sui(3 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            let rental = library::rent_book(
                &mut book,
                payment1,
                3,
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        // Try to rent again (should fail)
        ts::next_tx(&mut scenario, USER1);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment2 = mint_sui(3 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            // This should abort with EBookNotAvailable
            let rental2 = library::rent_book(
                &mut book,
                payment2,
                3,
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental2, USER1);
            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 6: Failure  Insufficient Payment 

    #[test]
    #[expected_failure(abort_code = library::EInsufficientPayment)]
    fun test_rent_insufficient_payment_fails() {
        let mut scenario = setup_test();
        let clock = create_test_clock(&mut scenario);
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            // Pay for 1 day but rent for 3 (insufficient)
            let payment = mint_sui(1 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            // This should abort with EInsufficientPayment
            let rental = library::rent_book(
                &mut book,
                payment,
                3, // Requesting 3 days
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 7: Failure  Invalid Rental Period (Too Short) 

    #[test]
    #[expected_failure(abort_code = library::EInvalidRentalPeriod)]
    fun test_rent_invalid_period_too_short_fails() {
        let mut scenario = setup_test();
        let clock = create_test_clock(&mut scenario);
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment = mint_sui(RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            // This should abort with EInvalidRentalPeriod (0 days)
            let rental = library::rent_book(
                &mut book,
                payment,
                0, // Invalid: 0 days
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 8: Failure  Invalid Rental Period (Too Long) 

    #[test]
    #[expected_failure(abort_code = library::EInvalidRentalPeriod)]
    fun test_rent_invalid_period_too_long_fails() {
        let mut scenario = setup_test();
        let clock = create_test_clock(&mut scenario);
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment = mint_sui(31 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            // This should abort with EInvalidRentalPeriod (31 days, max is 30)
            let rental = library::rent_book(
                &mut book,
                payment,
                31, // Invalid: more than 30 days
                &clock,
                ts::ctx(&mut scenario)
            );

            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }

    //  Test 9: Admin Mark Book Unavailable 

    #[test]
    fun test_admin_mark_unavailable() {
        let mut scenario = setup_test();
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, ADMIN);
        {
            let admin_cap = ts::take_from_sender<AdminCap>(&scenario);
            let mut book = ts::take_from_address<Book>(&scenario, USER1);

            // Admin marks book unavailable
            library::mark_book_unavailable(&admin_cap, &mut book);

            // Verify book is unavailable
            assert!(!library::is_available(&book), 0);

            ts::return_to_address(USER1, book);
            ts::return_to_sender(&scenario, admin_cap);
        };

        ts::end(scenario);
    }

    //  Test 10: Getter Functions 

    #[test]
    fun test_getter_functions() {
        let mut scenario = setup_test();
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            
            library::create_book(
                &mut library,
                string::utf8(b"1984"),
                string::utf8(b"George Orwell"),
                string::utf8(b"978-0451524935"),
                ts::ctx(&mut scenario)
            );

            // Test library getters
            assert!(library::get_total_books(&library) == 1, 5);
            assert!(library::get_admin(&library) == ADMIN, 6);

            ts::return_shared(library);
        };

        ts::next_tx(&mut scenario, USER1);
        {
            let book = ts::take_from_sender<Book>(&scenario);

            // Test all getter functions
            assert!(library::get_title(&book) == string::utf8(b"1984"), 0);
            assert!(library::get_author(&book) == string::utf8(b"George Orwell"), 1);
            assert!(library::get_isbn(&book) == string::utf8(b"978-0451524935"), 2);
            assert!(library::is_available(&book) == true, 3);
            assert!(library::get_owner(&book) == USER1, 4);

            // Test late fee calculation
            let fee = library::calculate_late_fee(5);
            assert!(fee == 5 * LATE_FEE_PER_DAY, 7);

            ts::return_to_sender(&scenario, book);
        };

        ts::end(scenario);
    }

    //  Test 11: Multiple Books in Library 

    #[test]
    fun test_multiple_books() {
        let mut scenario = setup_test();
        
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            
            // Create 3 books
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            library::create_test_book(&mut library, ts::ctx(&mut scenario));

            // Verify library tracks all books
            assert!(library::get_total_books(&library) == 3, 0);

            ts::return_shared(library);
        };

        ts::end(scenario);
    }

    //  Test 12: Complete Rental Cycle 

    #[test]
    fun test_complete_rental_cycle() {
        let mut scenario = setup_test();
        let mut clock = create_test_clock(&mut scenario);
        
        // Create book
        ts::next_tx(&mut scenario, USER1);
        {
            let mut library = ts::take_shared<Library>(&scenario);
            library::create_test_book(&mut library, ts::ctx(&mut scenario));
            ts::return_shared(library);
        };

        // Rent book
        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let payment = mint_sui(7 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            let rental = library::rent_book(
                &mut book,
                payment,
                7,
                &clock,
                ts::ctx(&mut scenario)
            );

            assert!(!library::is_available(&book), 0);
            transfer::public_transfer(rental, USER2);
            ts::return_to_address(USER1, book);
        };

        // Return book on time
        clock::increment_for_testing(&mut clock, 6 * MS_PER_DAY);
        ts::next_tx(&mut scenario, USER2);
        {
            let mut book = ts::take_from_address<Book>(&scenario, USER1);
            let rental = ts::take_from_sender<Rental>(&scenario);

            let late_fee = library::return_book(
                &mut book,
                rental,
                &clock,
                ts::ctx(&mut scenario)
            );

            assert!(late_fee == 0, 1);
            assert!(library::is_available(&book), 2);
            ts::return_to_address(USER1, book);
        };

        // Rent again by different user
        ts::next_tx(&mut scenario, USER1);
        {
            let mut book = ts::take_from_sender<Book>(&scenario);
            let payment = mint_sui(5 * RENTAL_PRICE_PER_DAY, ts::ctx(&mut scenario));
            
            let rental = library::rent_book(
                &mut book,
                payment,
                5,
                &clock,
                ts::ctx(&mut scenario)
            );

            assert!(!library::is_available(&book), 3);
            transfer::public_transfer(rental, USER1);
            ts::return_to_sender(&scenario, book);
        };

        clock::destroy_for_testing(clock);
        ts::end(scenario);
    }
}
