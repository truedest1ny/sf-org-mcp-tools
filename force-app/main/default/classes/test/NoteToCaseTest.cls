@isTest
private class NoteToCaseTest {

    @testSetup
    static void setupTestData() {
        Case testCase = new Case(
            Subject = 'Test Case for Comments',
            Description = 'Initial description',
            Priority = 'Medium',
            Status = 'New'
        );
        insert testCase;

        Account testAcc = new Account(Name = 'Test Account');
        insert testAcc;
    }

    @isTest
    static void testAddNoteToCase_Success() {
        Case c = [SELECT Id FROM Case LIMIT 1];

        NoteToCase.Request req = new NoteToCase.Request();
        req.caseId = c.Id;
        req.note = 'This is a test comment note.';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>{ req };

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size(), 'Should return one response');
        Assert.isTrue(responses[0].success, 'Operation should be successful');
        Assert.isNotNull(responses[0].commentId, 'Comment ID should be populated');
        Assert.areEqual(c.Id, responses[0].caseId, 'Case ID should match');
        Assert.isNull(responses[0].errorMessage, 'Error message should be null');

        List<CaseComment> insertedComments = [
            SELECT CommentBody, ParentId 
            FROM CaseComment 
            WHERE Id = :responses[0].commentId
        ];
        Assert.areEqual(1, insertedComments.size(), 'Comment should exist in database');
        Assert.areEqual('This is a test comment note.', insertedComments[0].CommentBody);
        Assert.areEqual(c.Id, insertedComments[0].ParentId);
    }

    @isTest
    static void testAddNoteToCase_EmptyCaseId() {
        NoteToCase.Request req = new NoteToCase.Request();
        req.caseId = '';
        req.note = 'Some note text';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>{ req };

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.contains('empty'));
    }

    @isTest
    static void testAddNoteToCase_InvalidIdFormat() {
        NoteToCase.Request req = new NoteToCase.Request();
        req.caseId = 'NotAnId';
        req.note = 'Some note text';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>{ req };

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.startsWith('Invalid ID format provided'));
    }

    @isTest
    static void testAddNoteToCase_WrongSObjectType() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        NoteToCase.Request req = new NoteToCase.Request();
        req.caseId = acc.Id;
        req.note = 'Some note text';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>{ req };

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.startsWith('Provided ID is not a Case record'));
    }

    @isTest
    static void testAddNoteToCase_EmptyNote() {
        Case c = [SELECT Id FROM Case LIMIT 1];

        NoteToCase.Request req = new NoteToCase.Request();
        req.caseId = c.Id;
        req.note = '';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>{ req };

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.contains('empty'));
    }

    @isTest
    static void testAddNoteToCase_CaseNotFound() {
        Id fakeCaseId = '500000000000000AAA';

        NoteToCase.Request req = new NoteToCase.Request();
        req.caseId = fakeCaseId;
        req.note = 'Some note text';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>{ req };

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.contains('Case was not found'));
    }

    @isTest
    static void testAddNoteToCase_BulkAndMixed() {
        Case c = [SELECT Id FROM Case LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id fakeCaseId = '500000000000000AAA';

        List<NoteToCase.Request> requests = new List<NoteToCase.Request>();

        NoteToCase.Request req1 = new NoteToCase.Request();
        req1.caseId = c.Id;
        req1.note = 'Bulk note 1';
        requests.add(req1);

        NoteToCase.Request req2 = new NoteToCase.Request();
        req2.caseId = '';
        req2.note = 'Bulk note 2';
        requests.add(req2);

        NoteToCase.Request req3 = new NoteToCase.Request();
        req3.caseId = acc.Id;
        req3.note = 'Bulk note 3';
        requests.add(req3);

        NoteToCase.Request req4 = new NoteToCase.Request();
        req4.caseId = fakeCaseId;
        req4.note = 'Bulk note 4';
        requests.add(req4);

        Test.startTest();
        List<NoteToCase.Response> responses = NoteToCase.addNoteToCase(requests);
        Test.stopTest();

        Assert.areEqual(4, responses.size(), 'Should return 4 responses matching input size');
        
        Assert.isTrue(responses[0].success);
        Assert.isNotNull(responses[0].commentId);
        
        Assert.isFalse(responses[1].success);
        
        Assert.isFalse(responses[2].success);
        
        Assert.isFalse(responses[3].success);
    }
}