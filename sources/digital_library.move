/// Digital Library System: A decentralized book lending platform on Sui
/// 
/// This module implements a complete digital library where users can:
///: Create book NFTs with unique metadata
///: Rent books for specified periods
///: Return books and calculate late fees
///: Manage library inventory
#[allow(unused_const)]
module digital_library::library {

    use std::string::{Self, String};
    use sui::event;
    use sui::clock::{Self, Clock};
    use sui::coin::{Self, Coin};
    use sui::sui::SUI;
    use sui::display;
    use sui::package;

    const EBookNotAvailable: u64 = 1;
    const ENotBookOwner: u64 = 2;
    const EInsufficientPayment: u64 = 3;
    const EBookAlreadyReturned: u64 = 4;
    const ERentalPeriodNotEnded: u64 = 5;
    const EInvalidRentalPeriod: u64 = 6;
    const EUnauthorized: u64 = 7;

    const RENTAL_PRICE_PER_DAY: u64 = 1_000_000_000; // 1 SUI per day
    const LATE_FEE_PER_DAY: u64 = 500_000_000; // 0.5 SUI per day late
    const MIN_RENTAL_DAYS: u64 = 1;
    const MAX_RENTAL_DAYS: u64 = 30;
    const MS_PER_DAY: u64 = 86_400_000; // Milliseconds in a day

    /// One Time Witness for publisher creation
    public struct LIBRARY has drop {}
    
    /// Book NFT representing a digital book in the library
    public struct Book has key, store {
        id: UID,
        title: String,
        author: String,
        isbn: String,
        is_available: bool,
        owner: address,
    }

    /// Shared Library object that tracks all books
    public struct Library has key {
        id: UID,
        total_books: u64,
        admin: address,
    }

    /// Rental receipt tracking a book rental
    public struct Rental has key, store {
        id: UID,
        book_id: ID,
        renter: address,
        rental_start: u64,
        rental_due: u64,
        is_returned: bool,
    }

    /// Admin capability for library management
    public struct AdminCap has key {
        id: UID,
    }
    
    /// Emitted when a new book is created
    public struct BookCreated has copy, drop {
        book_id: ID,
        title: String,
        author: String,
        isbn: String,
        owner: address,
    }

    /// Emitted when a book is rented
    public struct BookRented has copy, drop {
        book_id: ID,
        rental_id: ID,
        renter: address,
        rental_start: u64,
        rental_due: u64,
    }

    /// Emitted when a book is returned
    public struct BookReturned has copy, drop {
        book_id: ID,
        rental_id: ID,
        renter: address,
        return_time: u64,
        late_fee: u64,
        days_late: u64,
    }

    /// Emitted when a book is marked unavailable
    public struct BookUnavailable has copy, drop {
        book_id: ID,
        title: String,
    }

    /// Module initializer: sets up the library and display
    fun init(otw: LIBRARY, ctx: &mut TxContext) {
        // Create publisher for Display
        let publisher = package::claim(otw, ctx);

        // Create Display for Book
        let mut book_display = display::new<Book>(&publisher, ctx);
        display::add(&mut book_display, string::utf8(b"name"), string::utf8(b"{title}"));
        display::add(&mut book_display, string::utf8(b"description"), string::utf8(b"A digital book by {author}"));
        display::add(&mut book_display, string::utf8(b"isbn"), string::utf8(b"{isbn}"));
        display::add(&mut book_display, string::utf8(b"available"), string::utf8(b"{is_available}"));
        display::update_version(&mut book_display);
        
        // Transfer Display and Publisher to sender
        transfer::public_transfer(book_display, ctx.sender());
        transfer::public_transfer(publisher, ctx.sender());

        // Create shared Library object
        let library = Library {
            id: object::new(ctx),
            total_books: 0,
            admin: ctx.sender(),
        };
        transfer::share_object(library);

        // Create and transfer AdminCap to deployer
        let admin_cap = AdminCap {
            id: object::new(ctx),
        };
        transfer::transfer(admin_cap, ctx.sender());
    }

    /// Create a new book and add it to the library
    /// 
    /// # Arguments
    /// * library: Mutable reference to the shared Library
    /// * title: Title of the book
    /// * author: Author of the book
    /// * isbn: ISBN number of the book
    /// * ctx: Transaction context
    #[allow(lint(public_entry))]
    public entry fun create_book(
        library: &mut Library,
        title: String,
        author: String,
        isbn: String,
        ctx: &mut TxContext
    ) {
        let book_id = object::new(ctx);
        let book_id_copy = object::uid_to_inner(&book_id);
        
        let book = Book {
            id: book_id,
            title,
            author,
            isbn,
            is_available: true,
            owner: ctx.sender(),
        };

        // Increment total books in library
        library.total_books = library.total_books + 1;

        // Emit BookCreated event
        event::emit(BookCreated {
            book_id: book_id_copy,
            title: book.title,
            author: book.author,
            isbn: book.isbn,
            owner: ctx.sender(),
        });

        // Transfer book to creator
        transfer::public_transfer(book, ctx.sender());
    }

    /// Rent an available book for a specified number of days
    /// 
    /// # Arguments
    /// * book: Mutable reference to the book to rent
    /// * payment: Coin payment for rental
    /// * rental_days: Number of days to rent the book
    /// * clock: Clock for timestamp
    /// * ctx: Transaction context
    /// 
    /// # Returns
    /// Rental receipt object
    public fun rent_book(
        book: &mut Book,
        payment: Coin<SUI>,
        rental_days: u64,
        clock: &Clock,
        ctx: &mut TxContext
    ): Rental {
        // Validate book is available
        assert!(book.is_available, EBookNotAvailable);
        
        // Validate rental period
        assert!(rental_days >= MIN_RENTAL_DAYS, EInvalidRentalPeriod);
        assert!(rental_days <= MAX_RENTAL_DAYS, EInvalidRentalPeriod);

        // Calculate and validate payment
        let required_payment = RENTAL_PRICE_PER_DAY * rental_days;
        assert!(coin::value(&payment) >= required_payment, EInsufficientPayment);

        // Transfer payment to book owner
        transfer::public_transfer(payment, book.owner);

        // Mark book as unavailable
        book.is_available = false;

        // Calculate timestamps
        let current_time = clock::timestamp_ms(clock);
        let rental_due = current_time + (rental_days * MS_PER_DAY);

        // Create rental receipt
        let rental_id = object::new(ctx);
        let rental_id_copy = object::uid_to_inner(&rental_id);
        let book_id = object::id(book);

        let rental = Rental {
            id: rental_id,
            book_id,
            renter: ctx.sender(),
            rental_start: current_time,
            rental_due,
            is_returned: false,
        };

        // Emit BookRented event
        event::emit(BookRented {
            book_id,
            rental_id: rental_id_copy,
            renter: ctx.sender(),
            rental_start: current_time,
            rental_due,
        });

        rental
    }

    /// Return a rented book and calculate late fees if applicable
    /// 
    /// # Arguments
    /// * book: Mutable reference to the book being returned
    /// * rental: The rental receipt
    /// * clock: Clock for timestamp
    /// * _ctx: Transaction context (unused but required for signature)
    /// 
    /// # Returns
    /// Amount of late fee charged (0 if on time)
    public fun return_book(
        book: &mut Book,
        rental: Rental,
        clock: &Clock,
        _ctx: &mut TxContext
    ): u64 {
        // Validate rental hasn't already been returned
        assert!(!rental.is_returned, EBookAlreadyReturned);
        
        // Validate this is the correct book
        assert!(rental.book_id == object::id(book), ENotBookOwner);

        // Get current time
        let return_time = clock::timestamp_ms(clock);

        // Calculate late fee if applicable
        let (late_fee, days_late) = if (return_time > rental.rental_due) {
            let ms_late = return_time - rental.rental_due;
            // Calculate days late, rounding up for any partial day
            let days_late = if (ms_late % MS_PER_DAY == 0) {
                ms_late / MS_PER_DAY
            } else {
                (ms_late / MS_PER_DAY) + 1
            };
            let fee = days_late * LATE_FEE_PER_DAY;
            (fee, days_late)
        } else {
            (0, 0)
        };

        // Mark book as available again
        book.is_available = true;

        // Emit BookReturned event
        event::emit(BookReturned {
            book_id: rental.book_id,
            rental_id: object::uid_to_inner(&rental.id),
            renter: rental.renter,
            return_time,
            late_fee,
            days_late,
        });

        // Destroy rental receipt
        let Rental { id, book_id: _, renter: _, rental_start: _, rental_due: _, is_returned: _ } = rental;
        object::delete(id);

        late_fee
    }

    /// Pay late fee for a returned book
    /// 
    /// # Arguments
    /// * book: Reference to the book
    /// * payment: Coin payment for late fee
    /// * late_fee_amount: Expected late fee amount
    public fun pay_late_fee(
        book: &Book,
        payment: Coin<SUI>,
        late_fee_amount: u64,
    ) {
        // Validate payment matches late fee
        assert!(coin::value(&payment) >= late_fee_amount, EInsufficientPayment);
        
        // Transfer payment to book owner
        transfer::public_transfer(payment, book.owner);
    }

    /// Mark a book as unavailable (admin only)
    /// 
    /// # Arguments
    /// * _admin_cap: Admin capability proving authorization
    /// * book: Mutable reference to the book
    public fun mark_book_unavailable(
        _admin_cap: &AdminCap,
        book: &mut Book,
    ) {
        book.is_available = false;

        // Emit BookUnavailable event
        event::emit(BookUnavailable {
            book_id: object::id(book),
            title: book.title,
        });
    }

    /// Get the title of a book
    public fun get_title(book: &Book): String {
        book.title
    }

    /// Get the author of a book
    public fun get_author(book: &Book): String {
        book.author
    }

    /// Get the ISBN of a book
    public fun get_isbn(book: &Book): String {
        book.isbn
    }

    /// Check if a book is available for rental
    public fun is_available(book: &Book): bool {
        book.is_available
    }

    /// Get the owner of a book
    public fun get_owner(book: &Book): address {
        book.owner
    }

    /// Get the renter from a rental
    public fun get_renter(rental: &Rental): address {
        rental.renter
    }

    /// Get the rental start time
    public fun get_rental_start(rental: &Rental): u64 {
        rental.rental_start
    }

    /// Get the rental due date
    public fun get_rental_due(rental: &Rental): u64 {
        rental.rental_due
    }

    /// Check if a rental has been returned
    public fun is_returned(rental: &Rental): bool {
        rental.is_returned
    }

    /// Get the total number of books in the library
    public fun get_total_books(library: &Library): u64 {
        library.total_books
    }

    /// Get the library admin address
    public fun get_admin(library: &Library): address {
        library.admin
    }

    /// Calculate late fee for a given number of days
    public fun calculate_late_fee(days_late: u64): u64 {
        days_late * LATE_FEE_PER_DAY
    }

    #[test_only]
    /// Initialize module for testing
    public fun init_for_testing(ctx: &mut TxContext) {
        init(LIBRARY {}, ctx);
    }

    #[test_only]
    /// Create a test book
    public fun create_test_book(
        library: &mut Library,
        ctx: &mut TxContext
    ) {
        create_book(
            library,
            string::utf8(b"Test Book"),
            string::utf8(b"Test Author"),
            string::utf8(b"12:45:789"),
            ctx
        );
    }
}
