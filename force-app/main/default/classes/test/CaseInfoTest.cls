@isTest
private class CaseInfoTest {

    @testSetup
    static void setupTestData() {
        Case testCase = new Case(
            Subject = 'Issue with billing integration',
            Description = 'Customer reports failure during payment processing.',
            Priority = 'High',
            Status = 'New'
        );
        insert testCase;

        EmailMessage testEmail = new EmailMessage(
            ParentId = testCase.Id,
            Subject = 'Payment failed',
            TextBody = 'Hello, my payment did not go through.',
            Incoming = true,
            Status = '0'
        );
        insert testEmail;
    }

    @isTest
    static void testGetCaseInfo_ValidId() {
        Case c = [SELECT Id, Subject FROM Case LIMIT 1];

        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = c.Id;

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isTrue(responses[0].output.contains(c.Id));
        Assert.isTrue(responses[0].output.contains('Issue with billing integration'));
        Assert.isTrue(responses[0].output.contains('Payment failed'));
    }

    @isTest
    static void testGetCaseInfo_EmptyInput() {
        CaseInfo.Request req1 = new CaseInfo.Request();
        req1.caseId = '';

        CaseInfo.Request req2 = new CaseInfo.Request();
        req2.caseId = null;

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req1, req2 };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(2, responses.size());
        Assert.areEqual('Input is empty', responses[0].output);
        Assert.areEqual('Input is empty', responses[1].output);
    }

    @isTest
    static void testGetCaseInfo_InvalidIdFormat() {
        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = 'InvalidFormat123';

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isTrue(responses[0].output.startsWith('Invalid ID for Case provided'));
    }

    @isTest
    static void testGetCaseInfo_NotFoundId() {
        Id fakeCaseId = '500000000000000AAA';

        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = fakeCaseId;

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isTrue(responses[0].output.contains('Case was not found by ID'));
    }

    @isTest
    static void testGetCaseInfo_BulkAndMixedRequests() {
        Case c = [SELECT Id FROM Case LIMIT 1];
        Id fakeCaseId = '500000000000000AAA';

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>();

        CaseInfo.Request req1 = new CaseInfo.Request();
        req1.caseId = c.Id;
        requests.add(req1);

        CaseInfo.Request req2 = new CaseInfo.Request();
        req2.caseId = '';
        requests.add(req2);

        CaseInfo.Request req3 = new CaseInfo.Request();
        req3.caseId = 'BadId';
        requests.add(req3);

        CaseInfo.Request req4 = new CaseInfo.Request();
        req4.caseId = fakeCaseId;
        requests.add(req4);

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(4, responses.size());
        Assert.isTrue(responses[0].output.contains(c.Id));
        Assert.areEqual('Input is empty', responses[1].output);
        Assert.isTrue(responses[2].output.startsWith('Invalid ID for Case provided'));
        Assert.isTrue(responses[3].output.contains('Case was not found by ID'));
    }
}