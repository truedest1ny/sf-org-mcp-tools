@isTest
private class CustomerSummaryTest {

    @testSetup
    static void setupTestData() {
        Account acc1 = new Account(Name = 'Smith Home Services');
        Account acc2 = new Account(Name = 'Brown LLC');
        insert new List<Account>{acc1, acc2};

        List<Contact> testContacts = new List<Contact>{
            new Contact(FirstName = 'John', LastName = 'Smith', Phone = '+15551234567', Email = 'john.smith@brightwater.test', AccountId = acc1.Id),
            new Contact(FirstName = 'Alex', LastName = 'Brown', Phone = '+15551112233', Email = 'a.brown@test.com', AccountId = acc2.Id),
            new Contact(FirstName = 'Alex', LastName = 'Davis', Phone = '+15554445566', Email = 'a.davis@test.com'),
            new Contact(FirstName = 'Mary', LastName = 'Johnson', Email = 'mary.johnson@test.com')
        };
        insert testContacts;
    }

    @isTest
    static void testSingleMatch() {
        CustomerSummary.Request req = new CustomerSummary.Request();
        req.searchTerm = 'John';
        
        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(new List<CustomerSummary.Request>{req});
        Test.stopTest();

        Assert.areEqual(1, responses.size(), 'Should return exactly one response.');
        Assert.isTrue(responses[0].output.contains('John'), 'Output should contain the matched contact first name.');
        Assert.isTrue(responses[0].output.contains('Smith Home Services'), 'Output should contain the related account name.');
    }

    @isTest
    static void testMultipleMatches() {
        CustomerSummary.Request req = new CustomerSummary.Request();
        req.searchTerm = 'Alex';
        
        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(new List<CustomerSummary.Request>{req});
        Test.stopTest();

        Assert.areEqual(1, responses.size(), 'Should return one response for the request.');
        Assert.isTrue(responses[0].output.contains('Found more than one contact'), 'Output should indicate multiple matches found.');
    }

    @isTest
    static void testNoMatch() {
        CustomerSummary.Request req = new CustomerSummary.Request();
        req.searchTerm = 'NonExistentName';
        
        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(new List<CustomerSummary.Request>{req});
        Test.stopTest();

        Assert.areEqual(1, responses.size(), 'Should return one response.');
        Assert.isTrue(responses[0].output.contains('No matching contacts found'), 'Output should report no matches.');
    }

    @isTest
    static void testBlankSearchTerm() {
        CustomerSummary.Request req = new CustomerSummary.Request();
        req.searchTerm = '';
        
        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(new List<CustomerSummary.Request>{req});
        Test.stopTest();

        Assert.areEqual(1, responses.size(), 'Should return one response.');
        Assert.isTrue(responses[0].output.contains('No search term was provided'), 'Output should report missing search term.');
    }

    @isTest
    static void testEmptyRequestsList() {
        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(new List<CustomerSummary.Request>());
        Test.stopTest();

        Assert.isTrue(responses.isEmpty(), 'Responses list should be empty when empty input is provided.');
    }

    @isTest
    static void testBatchRequests() {
        CustomerSummary.Request req1 = new CustomerSummary.Request();
        req1.searchTerm = 'John';

        CustomerSummary.Request req2 = new CustomerSummary.Request();
        req2.searchTerm = 'Mary';

        CustomerSummary.Request req3 = new CustomerSummary.Request();
        req3.searchTerm = '';

        List<CustomerSummary.Request> batch = new List<CustomerSummary.Request>{req1, req2, req3};

        Test.startTest();
        List<CustomerSummary.Response> responses = CustomerSummary.getCustomerInfo(batch);
        Test.stopTest();

        Assert.areEqual(3, responses.size(), 'Should return a response for each request in the batch (1-to-1 mapping).');
        Assert.isTrue(responses[0].output.contains('John'), 'First response should match John.');
        Assert.isTrue(responses[1].output.contains('Mary'), 'Second response should match Mary.');
        Assert.isTrue(responses[2].output.contains('No search term was provided'), 'Third response should report missing term.');
    }
}