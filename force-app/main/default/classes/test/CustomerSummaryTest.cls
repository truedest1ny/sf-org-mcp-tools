@isTest
private class CustomerSummaryTest {
    private static final String NO_TERM_MESSAGE = 'No search term was provided';
    private static final String QUERY_ERROR_MESSAGE = 'Unexpected error while querying data occured';

    @testSetup
    static void setupTestData() {
        Account smithAcc = new Account(Name = 'Smith Home Services');
        Account brownAcc = new Account(Name = 'Brown LLC');
        insert new List<Account>{ smithAcc, brownAcc };

        insert new List<Contact>{
            new Contact(FirstName = 'John', LastName = 'Smith', Phone = '+15551234567', Email = 'john.smith@brightwater.test', AccountId = smithAcc.Id),
            new Contact(FirstName = 'Jane', LastName = 'Smithers'),
            new Contact(FirstName = 'Alex', LastName = 'Brown', Phone = '+15551112233', Email = 'a.brown@test.com', AccountId = brownAcc.Id),
            new Contact(FirstName = 'Alex', LastName = 'Davis', Phone = '+15554445566', Email = 'a.davis@test.com'),
            new Contact(FirstName = 'Mary', LastName = 'Johnson', Email = 'mary.johnson@test.com'),
            new Contact(LastName = 'Cher'),
            new Contact(FirstName = 'Patrick', LastName = 'O\'Brien'),
            new Contact(FirstName = 'Иван', LastName = 'Петров'),
            new Contact(FirstName = 'Anna-Maria', LastName = 'Lopez'),
            new Contact(Salutation = 'Dr.', FirstName = 'Walter', LastName = 'White'),
            new Contact(FirstName = 'Pure', LastName = 'Rate%'),
            new Contact(FirstName = 'Snake', LastName = 'Case_Name'),
            new Contact(FirstName = 'Back', LastName = 'Back\\Slash')
        };
    }

    // ---------- Happy path ----------

    @isTest
    static void shouldReturnSingleContact_WhenFirstNameMatchesUniquely() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Patrick' });

        Assert.areEqual(1, responses.size(), 'One response per request');
        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.isNull(responses[0].message, 'No error expected');
        Assert.areEqual(new Set<String>{ 'O\'Brien' }, lastNames(responses[0]), 'Only Patrick O\'Brien should match');
    }

    @isTest
    static void shouldReturnContact_WhenFullNameMatches() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'John Smith' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.areEqual(new Set<String>{ 'Smith' }, lastNames(responses[0]), 'Only John Smith should match the full name');
        Assert.areEqual(1, responses[0].contacts.size(), 'Exactly one contact expected');
    }

    @isTest
    static void shouldReturnMultipleContacts_WhenPartialMatchesSeveral() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Alex' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.areEqual(2, responses[0].contacts.size(), 'Both Alex contacts expected');
        Assert.areEqual(new Set<String>{ 'Brown', 'Davis' }, lastNames(responses[0]), 'Alex Brown and Alex Davis expected');
    }

    @isTest
    static void shouldMatchSubstringAcrossFirstAndLastNames() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'John' });

        Assert.areEqual(
            new Set<String>{ 'Smith', 'Johnson' },
            lastNames(responses[0]),
            'John should match first name John Smith and last name Mary Johnson'
        );
    }

    @isTest
    static void shouldMatchPartialLastName() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'smit' });

        Assert.areEqual(
            new Set<String>{ 'Smith', 'Smithers' },
            lastNames(responses[0]),
            'Partial last name should match Smith and Smithers'
        );
    }

    @isTest
    static void shouldBeCaseInsensitive() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'jOhN sMiTh', 'PATRICK' });

        Assert.areEqual(new Set<String>{ 'Smith' }, lastNames(responses[0]), 'Mixed case full name should match');
        Assert.areEqual(new Set<String>{ 'O\'Brien' }, lastNames(responses[1]), 'Upper case first name should match');
    }

    @isTest
    static void shouldTrimSearchTerm() {
        List<CustomerSummary.Response> responses = run(new List<String>{ '   John Smith \t' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.areEqual(new Set<String>{ 'Smith' }, lastNames(responses[0]), 'Surrounding whitespace should be ignored');
    }

    @isTest
    static void shouldMatchHyphenatedName() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Anna-Maria', 'a-m' });

        Assert.areEqual(new Set<String>{ 'Lopez' }, lastNames(responses[0]), 'Hyphenated first name should match');
        Assert.areEqual(new Set<String>{ 'Lopez' }, lastNames(responses[1]), 'Hyphen fragment should match');
    }

    @isTest
    static void shouldMatchNonLatinNamesCaseInsensitively() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'иван', 'ПЕТРОВ', 'иван петров' });

        for (CustomerSummary.Response r : responses) {
            Assert.isTrue(r.success, 'Search should succeed');
            Assert.areEqual(new Set<String>{ 'Петров' }, lastNames(r), 'Cyrillic name should match regardless of case');
        }
    }

    @isTest
    static void shouldMatchContactWithoutFirstName() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Cher' });

        Assert.areEqual(1, responses[0].contacts.size(), 'Contact with only last name should match');
        Map<String, Object> dto = dtoMaps(responses[0])[0];
        Assert.isNull(dto.get('firstName'), 'First name should be null');
        Assert.areEqual('Cher', dto.get('lastName'), 'Last name should be mapped');
    }

    // ---------- No match ----------

    @isTest
    static void shouldReturnEmptyList_WhenNothingMatches() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'NonExistentName' });

        Assert.isTrue(responses[0].success, 'No match is still a successful search');
        Assert.isNotNull(responses[0].contacts, 'Contacts list should be empty, not null');
        Assert.isTrue(responses[0].contacts.isEmpty(), 'No contacts expected');
        Assert.isNull(responses[0].message, 'No error expected');
    }

    @isTest
    static void shouldNotMatchByAccountName() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Home Services' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.isTrue(responses[0].contacts.isEmpty(), 'Search is by contact name only, not by account name');
    }

    @isTest
    static void shouldNotMatchWhenWordOrderIsReversed() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Smith John', 'Smith, John' });

        Assert.isTrue(responses[0].contacts.isEmpty(), 'Reversed order should not match');
        Assert.isTrue(responses[1].contacts.isEmpty(), 'Comma-separated order should not match');
    }

    @isTest
    static void shouldNotMatchWhenSearchTermHasExtraInnerSpaces() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'John  Smith' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.isTrue(responses[0].contacts.isEmpty(), 'Double space between words does not match single-space full name');
    }

    @isTest
    static void shouldNotMatchBySalutation() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Walter White', 'Dr. Walter' });

        Assert.areEqual(new Set<String>{ 'White' }, lastNames(responses[0]), 'Walter White should be found without salutation');
        Assert.isTrue(responses[1].success, 'Search should succeed');
        Assert.isTrue(responses[1].contacts.isEmpty(), 'Salutation is part of Name in SOQL but excluded from the Apex name filter');
    }

    // ---------- Invalid input ----------

    @isTest
    static void shouldReturnError_WhenSearchTermIsNull() {
        List<CustomerSummary.Response> responses = run(new List<String>{ null });

        Assert.areEqual(1, responses.size(), 'One response per request');
        Assert.isFalse(responses[0].success, 'Null term should fail');
        Assert.areEqual(NO_TERM_MESSAGE, responses[0].message, 'Error message should report missing term');
        Assert.isNull(responses[0].contacts, 'No contacts on error');
    }

    @isTest
    static void shouldReturnError_WhenSearchTermIsEmpty() {
        List<CustomerSummary.Response> responses = run(new List<String>{ '' });

        Assert.isFalse(responses[0].success, 'Empty term should fail');
        Assert.areEqual(NO_TERM_MESSAGE, responses[0].message, 'Error message should report missing term');
    }

    @isTest
    static void shouldReturnError_WhenSearchTermIsWhitespaceOnly() {
        String whitespace = String.fromCharArray(new List<Integer>{ 32, 9, 10, 13, 32 });
        List<CustomerSummary.Response> responses = run(new List<String>{ '   ', whitespace });

        for (CustomerSummary.Response r : responses) {
            Assert.isFalse(r.success, 'Whitespace-only term should fail');
            Assert.areEqual(NO_TERM_MESSAGE, r.message, 'Error message should report missing term');
        }
    }

    @isTest
    static void shouldReturnError_WhenSearchTermIsUnicodeWhitespaceOnly() {
        String nbsp = String.fromCharArray(new List<Integer>{ 160, 160 });
        String ideographic = String.fromCharArray(new List<Integer>{ 12288 });
        String zeroWidth = String.fromCharArray(new List<Integer>{ 8203, 8204, 8205 });
        String bom = String.fromCharArray(new List<Integer>{ 65279 });
        String mixed = String.fromCharArray(new List<Integer>{ 32, 160, 8203, 12288, 65279 });
        List<CustomerSummary.Response> responses = run(new List<String>{ nbsp, ideographic, zeroWidth, bom, mixed });

        for (CustomerSummary.Response r : responses) {
            Assert.isFalse(r.success, 'Unicode whitespace-only term should fail');
            Assert.areEqual(NO_TERM_MESSAGE, r.message, 'Error message should report missing term');
        }
    }

    @isTest
    static void shouldReturnEmptyResponses_WhenRequestListIsEmpty() {
        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(new List<CustomerSummary.Request>());
        Test.stopTest();

        Assert.isNotNull(responses, 'Response list should not be null');
        Assert.isTrue(responses.isEmpty(), 'No responses for empty input');
    }

    @isTest
    static void shouldReturnError_WhenRequestElementIsNull() {
        CustomerSummary.Request valid = new CustomerSummary.Request();
        valid.searchTerm = 'Patrick';

        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(
            new List<CustomerSummary.Request>{ null, valid }
        );
        Test.stopTest();

        Assert.areEqual(2, responses.size(), 'One response per request, including null element');
        Assert.isFalse(responses[0].success, 'Null request should fail');
        Assert.areEqual(NO_TERM_MESSAGE, responses[0].message, 'Error message should report missing term');
        Assert.isTrue(responses[1].success, 'Valid request next to a null one should still succeed');
        Assert.areEqual(1, responses[1].contacts.size(), 'Valid request should return its match');
    }

    // ---------- LIKE wildcards, escaping, injection ----------

    @isTest
    static void shouldTreatPercentAsLiteral() {
        List<CustomerSummary.Response> responses = run(new List<String>{ '%' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.areEqual(new Set<String>{ 'Rate%' }, lastNames(responses[0]), 'Percent must not act as a wildcard');
    }

    @isTest
    static void shouldTreatUnderscoreAsLiteral() {
        List<CustomerSummary.Response> responses = run(new List<String>{ '_', 'Sn_ke' });

        Assert.areEqual(new Set<String>{ 'Case_Name' }, lastNames(responses[0]), 'Underscore must match only a literal underscore');
        Assert.isTrue(responses[1].contacts.isEmpty(), 'Underscore must not act as a single-char wildcard');
    }

    @isTest
    static void shouldFindContact_WhenTermContainsBackslash() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Back\\Slash' });

        Assert.isTrue(responses[0].success, 'Backslash in term must not break the query: ' + responses[0].message);
        Assert.areEqual(new Set<String>{ 'Back\\Slash' }, lastNames(responses[0]), 'Contact with a backslash should be found');
    }

    @isTest
    static void shouldHandleApostrophe() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'O\'Brien', 'Patrick O\'Brien' });

        for (CustomerSummary.Response r : responses) {
            Assert.isTrue(r.success, 'Apostrophe must not break the query: ' + r.message);
            Assert.areEqual(new Set<String>{ 'O\'Brien' }, lastNames(r), 'Contact with an apostrophe should be found');
        }
    }

    @isTest
    static void shouldNotAllowSoqlInjection() {
        List<CustomerSummary.Response> responses = run(
            new List<String>{ '\' OR Name != \'', '%\' OR Id != null OR Name LIKE \'%', 'x\'; DELETE', '" OR ""="' }
        );

        for (CustomerSummary.Response r : responses) {
            Assert.isTrue(r.success, 'Injection attempt should be treated as plain text: ' + r.message);
            Assert.isTrue(r.contacts.isEmpty(), 'Injection attempt must not return any contacts');
        }
        Assert.isTrue([SELECT COUNT() FROM Contact] > 0, 'Contacts must remain intact');
    }

    // ---------- DTO mapping ----------

    @isTest
    static void shouldMapAllFields_WhenContactIsFullyPopulated() {
        Contact expected = [SELECT Id FROM Contact WHERE LastName = 'Smith' LIMIT 1];

        List<CustomerSummary.Response> responses = run(new List<String>{ 'John Smith' });

        Map<String, Object> dto = dtoMaps(responses[0])[0];
        Assert.areEqual(String.valueOf(expected.Id), dto.get('id'), 'Id should be mapped');
        Assert.areEqual('John', dto.get('firstName'), 'First name should be mapped');
        Assert.areEqual('Smith', dto.get('lastName'), 'Last name should be mapped');
        Assert.areEqual('john.smith@brightwater.test', dto.get('email'), 'Email should be mapped');
        Assert.areEqual('+15551234567', dto.get('phone'), 'Phone should be mapped');
        Assert.areEqual('Smith Home Services', dto.get('accountName'), 'Account name should be mapped');
    }

    @isTest
    static void shouldLeaveOptionalFieldsNull_WhenContactHasNoPhoneAndAccount() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Mary' });

        Map<String, Object> dto = dtoMaps(responses[0])[0];
        Assert.areEqual('Mary', dto.get('firstName'), 'First name should be mapped');
        Assert.areEqual('mary.johnson@test.com', dto.get('email'), 'Email should be mapped');
        Assert.isNull(dto.get('phone'), 'Phone should be null');
        Assert.isNull(dto.get('accountName'), 'Account name should be null');
    }

    @isTest
    static void shouldLeaveEmailAndPhoneNull_WhenContactHasNeither() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'Jane Smithers' });

        Map<String, Object> dto = dtoMaps(responses[0])[0];
        Assert.isNull(dto.get('email'), 'Email should be null');
        Assert.isNull(dto.get('phone'), 'Phone should be null');
        Assert.isNull(dto.get('accountName'), 'Account name should be null');
    }

    // ---------- Batches ----------

    @isTest
    static void shouldKeepOneToOneOrderingAndIsolateResults_InMixedBatch() {
        List<CustomerSummary.Response> responses = run(
            new List<String>{ 'Patrick', '', 'NonExistentName', 'Alex', null, 'Mary', 'Alex' }
        );

        Assert.areEqual(7, responses.size(), 'One response per request');
        Assert.areEqual(new Set<String>{ 'O\'Brien' }, lastNames(responses[0]), 'Request 0 should match only Patrick');
        Assert.isFalse(responses[1].success, 'Request 1 (empty) should fail');
        Assert.areEqual(NO_TERM_MESSAGE, responses[1].message, 'Request 1 error message');
        Assert.isTrue(responses[2].success, 'Request 2 (no match) should succeed');
        Assert.isTrue(responses[2].contacts.isEmpty(), 'Request 2 should have no contacts');
        Assert.areEqual(new Set<String>{ 'Brown', 'Davis' }, lastNames(responses[3]), 'Request 3 should match only Alex contacts');
        Assert.isFalse(responses[4].success, 'Request 4 (null) should fail');
        Assert.areEqual(new Set<String>{ 'Johnson' }, lastNames(responses[5]), 'Request 5 should match only Mary');
        Assert.areEqual(new Set<String>{ 'Brown', 'Davis' }, lastNames(responses[6]), 'Duplicate term should return the same results');
    }

    @isTest
    static void shouldNotLeakMatchesBetweenRequests_WhenTermsOverlap() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'John Smith', 'Jane', 'Smithers' });

        Assert.areEqual(new Set<String>{ 'Smith' }, lastNames(responses[0]), 'John Smith must not include Smithers');
        Assert.areEqual(new Set<String>{ 'Smithers' }, lastNames(responses[1]), 'Jane must match only Jane Smithers');
        Assert.areEqual(new Set<String>{ 'Smithers' }, lastNames(responses[2]), 'Smithers must match only Jane Smithers');
    }

    @isTest
    static void shouldHandleBulkRequests_With251DistinctTerms() {
        List<Contact> bulkContacts = new List<Contact>();
        for (Integer i = 0; i < 251; i++) {
            bulkContacts.add(new Contact(FirstName = 'Bulk', LastName = 'Customer' + String.valueOf(1000 + i)));
        }
        insert bulkContacts;

        List<String> terms = new List<String>();
        for (Integer i = 0; i < 251; i++) {
            terms.add('Customer' + String.valueOf(1000 + i));
        }

        List<CustomerSummary.Response> responses = run(terms);

        Assert.areEqual(251, responses.size(), 'One response per request');
        for (Integer i = 0; i < 251; i++) {
            Assert.isTrue(responses[i].success, 'Request ' + i + ' should succeed: ' + responses[i].message);
            Assert.areEqual(
                new Set<String>{ terms[i] },
                lastNames(responses[i]),
                'Request ' + i + ' should match exactly its own contact'
            );
        }
    }

    @isTest
    static void shouldHandleBulkRequests_With251IdenticalTerms() {
        List<String> terms = new List<String>();
        for (Integer i = 0; i < 251; i++) {
            terms.add('Alex');
        }

        List<CustomerSummary.Response> responses = run(terms);

        Assert.areEqual(251, responses.size(), 'One response per request');
        for (CustomerSummary.Response r : responses) {
            Assert.isTrue(r.success, 'Each request should succeed');
            Assert.areEqual(2, r.contacts.size(), 'Each request should return both Alex contacts');
        }
    }

    // ---------- Failure isolation, limits, security ----------

    @isTest
    static void shouldNotFailValidRequests_WhenAnotherTermIsExtremelyLong() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'a'.repeat(5000), 'Patrick' });

        Assert.isNotNull(responses[0].success, 'Overlong term should get a definite result');
        Assert.isTrue(responses[1].success, 'Valid request must not fail because of another request: ' + responses[1].message);
        Assert.areEqual(new Set<String>{ 'O\'Brien' }, lastNames(responses[1]), 'Valid request should still return its match');
    }

    @isTest
    static void shouldReturnEmptyResult_WhenLongTermWithinLikeLimit() {
        List<CustomerSummary.Response> responses = run(new List<String>{ 'a'.repeat(300) });

        Assert.isTrue(responses[0].success, 'Long term within limits should succeed: ' + responses[0].message);
        Assert.isTrue(responses[0].contacts.isEmpty(), 'Nothing should match');
    }

    @isTest
    static void shouldReturnQueryError_WhenUserHasNoContactAccess() {
        User restricted = new User(
            Alias = 'nocon',
            Email = 'noaccess@customersummary.test',
            EmailEncodingKey = 'UTF-8',
            LastName = 'NoAccess',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1].Id,
            TimeZoneSidKey = 'America/Los_Angeles',
            UserName = 'noaccess' + System.currentTimeMillis() + '@customersummary.test'
        );
        insert restricted;

        List<CustomerSummary.Response> responses;
        System.runAs(restricted) {
            responses = run(new List<String>{ 'John', '' });
        }

        Assert.areEqual(2, responses.size(), 'One response per request');
        Assert.isFalse(responses[0].success, 'Query without Contact access should fail');
        Assert.areEqual(QUERY_ERROR_MESSAGE, responses[0].message, 'Query error message expected');
        Assert.isNull(responses[0].contacts, 'No data may leak to a user without access');
        Assert.isFalse(responses[1].success, 'Second request should fail as well');
        Assert.areEqual(QUERY_ERROR_MESSAGE, responses[1].message, 'Query failure is reported for every request in the batch');
    }

    // ---------- Response size limit ----------

    @isTest
    static void shouldReturnAllContactsWithoutMessage_WhenMatchesEqualLimit() {
        insertOverflowContacts(20);

        List<CustomerSummary.Response> responses = run(new List<String>{ 'Overflow' });

        Assert.isTrue(responses[0].success, 'Search should succeed');
        Assert.areEqual(20, responses[0].contacts.size(), 'All 20 matches fit into the limit');
        Assert.isNull(responses[0].message, 'No truncation message expected at the limit');
    }

    @isTest
    static void shouldTruncateTo20AndExplain_WhenMatchesExceedLimit() {
        insertOverflowContacts(21);

        List<CustomerSummary.Response> responses = run(new List<String>{ 'Overflow' });

        Assert.isTrue(responses[0].success, 'Truncation is not a failure');
        Assert.areEqual(20, responses[0].contacts.size(), 'Response must be capped at 20 records');
        Assert.isNotNull(responses[0].message, 'Truncation message expected');
        Assert.isTrue(responses[0].message.contains('21'), 'Message should include the total number of matches');
        Assert.isTrue(responses[0].message.contains('20'), 'Message should include the limit');
    }

    @isTest
    static void shouldReturnAllContactsWithoutMessage_WhenMatchesAreBelowLimit() {
        insertOverflowContacts(19);

        List<CustomerSummary.Response> responses = run(new List<String>{ 'Overflow' });

        Assert.areEqual(19, responses[0].contacts.size(), 'All 19 matches expected');
        Assert.isNull(responses[0].message, 'No truncation message expected');
    }

    @isTest
    static void shouldTruncateOnlyOverflowingRequest_InBatch() {
        insertOverflowContacts(25);

        List<CustomerSummary.Response> responses = run(new List<String>{ 'Overflow', 'Patrick', 'Overflow' });

        Assert.areEqual(20, responses[0].contacts.size(), 'First request is capped');
        Assert.isNotNull(responses[0].message, 'First request carries the truncation message');
        Assert.areEqual(new Set<String>{ 'O\'Brien' }, lastNames(responses[1]), 'Small request is not affected');
        Assert.isNull(responses[1].message, 'Small request has no message');
        Assert.areEqual(20, responses[2].contacts.size(), 'Duplicate overflowing request is capped as well');
        Assert.isNotNull(responses[2].message, 'Duplicate request carries the truncation message');
    }

    @isTest
    static void shouldReturnDistinctContacts_WhenResponseIsTruncated() {
        insertOverflowContacts(25);

        List<CustomerSummary.Response> responses = run(new List<String>{ 'Overflow' });

        Assert.areEqual(20, lastNames(responses[0]).size(), 'Truncated response must not contain duplicates');
    }

    // ---------- Helpers ----------

    private static List<CustomerSummary.Response> run(List<String> terms) {
        List<CustomerSummary.Request> requests = new List<CustomerSummary.Request>();
        for (String term : terms) {
            CustomerSummary.Request req = new CustomerSummary.Request();
            req.searchTerm = term;
            requests.add(req);
        }

        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(requests);
        Test.stopTest();
        return responses;
    }

    private static void insertOverflowContacts(Integer count) {
        List<Contact> contacts = new List<Contact>();
        for (Integer i = 0; i < count; i++) {
            contacts.add(new Contact(FirstName = 'Limit', LastName = 'Overflow' + String.valueOf(100 + i)));
        }
        insert contacts;
    }

    private static List<Map<String, Object>> dtoMaps(CustomerSummary.Response response) {
        List<Map<String, Object>> result = new List<Map<String, Object>>();
        if (response.contacts == null) {
            return result;
        }
        List<Object> raw = (List<Object>) JSON.deserializeUntyped(JSON.serialize(response.contacts));
        for (Object item : raw) {
            result.add((Map<String, Object>) item);
        }
        return result;
    }

    private static Set<String> lastNames(CustomerSummary.Response response) {
        Set<String> names = new Set<String>();
        for (Map<String, Object> dto : dtoMaps(response)) {
            names.add((String) dto.get('lastName'));
        }
        return names;
    }
}
