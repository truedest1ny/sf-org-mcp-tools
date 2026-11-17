@isTest
private class CaseEscalationTest {
    @isTest
    static void testEscalate_Success() {
        Case c = createCase('New', false, 'Low');

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{ buildRequest(c.Id, 'Customer is blocked') }
        );
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isTrue(responses[0].success);
        Assert.areEqual(c.Id, responses[0].caseId);
        Assert.isNotNull(responses[0].escalationNoteId);
        Assert.isNull(responses[0].errorMessage);

        Case updated = [SELECT Status, IsEscalated, Priority FROM Case WHERE Id = :c.Id];
        Assert.areEqual('Escalated', updated.Status);
        Assert.isTrue(updated.IsEscalated);
        Assert.areEqual('High', updated.Priority);

        CaseComment note = [
            SELECT CommentBody, ParentId FROM CaseComment WHERE Id = :responses[0].escalationNoteId
        ];
        Assert.areEqual('Customer is blocked', note.CommentBody);
        Assert.areEqual(c.Id, note.ParentId);
    }

    @isTest
    static void testEscalate_EmptyCaseId() {
        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{
                buildRequest('', 'reason'),
                buildRequest('   ', 'reason'),
                buildRequest(null, 'reason')
            }
        );
        Test.stopTest();

        Assert.areEqual(3, responses.size());
        for (CaseEscalation.Response r : responses) {
            Assert.isFalse(r.success);
            Assert.areEqual('Provided Case ID is empty', r.errorMessage);
        }
    }

    @isTest
    static void testEscalate_InvalidIdFormat() {
        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{ buildRequest('NotAnId', 'reason') }
        );
        Test.stopTest();

        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.startsWith('Invalid ID format'));
    }

    @isTest
    static void testEscalate_NotCaseId() {
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{ buildRequest(acc.Id, 'reason') }
        );
        Test.stopTest();

        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.startsWith('Provided ID is not a Case record'));
        Assert.isNull(responses[0].caseId);
    }

    @isTest
    static void testEscalate_BlankReason() {
        Case c = createCase('New', false, 'Low');

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{
                buildRequest(c.Id, ''),
                buildRequest(c.Id, '   '),
                buildRequest(c.Id, null),
                buildRequest(c.Id, String.fromCharArray(new List<Integer>{ 32, 160, 8203, 12288, 65279 }))
            }
        );
        Test.stopTest();

        for (CaseEscalation.Response r : responses) {
            Assert.isFalse(r.success);
            Assert.areEqual('Inputted case escalate reason is empty', r.errorMessage);
        }
        Assert.areEqual('New', [SELECT Status FROM Case WHERE Id = :c.Id].Status);
        Assert.areEqual(0, [SELECT COUNT() FROM CaseComment WHERE ParentId = :c.Id]);
    }

    @isTest
    static void testEscalate_CaseNotFound() {
        Case c = createCase('New', false, 'Low');
        Id missingId = c.Id;
        delete c;

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{ buildRequest(missingId, 'reason') }
        );
        Test.stopTest();

        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.startsWith('Case was not found'));
    }

    @isTest
    static void testEscalate_AlreadyEscalated() {
        Case c = createCase('Escalated', true, 'High');

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{ buildRequest(c.Id, 'reason') }
        );
        Test.stopTest();

        Assert.isFalse(responses[0].success);
        Assert.areEqual('Requested Case has already been escalated', responses[0].errorMessage);
        Assert.areEqual(0, [SELECT COUNT() FROM CaseComment WHERE ParentId = :c.Id]);
    }

    @isTest
    static void testEscalate_ClosedCase() {
        Case c = createCase('Closed', false, 'Low');

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{ buildRequest(c.Id, 'reason') }
        );
        Test.stopTest();

        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].errorMessage.contains('closed'));
        Assert.areEqual(0, [SELECT COUNT() FROM CaseComment WHERE ParentId = :c.Id]);
    }

    @isTest
    static void testEscalate_DuplicateCaseIds() {
        Case c = createCase('New', false, 'Low');

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{
                buildRequest(c.Id, 'first'),
                buildRequest(c.Id, 'second')
            }
        );
        Test.stopTest();

        Assert.isTrue(responses[0].success);
        Assert.isFalse(responses[1].success);
        Assert.areEqual('Duplicate Case ID in the request', responses[1].errorMessage);
        Assert.areEqual(1, [SELECT COUNT() FROM CaseComment WHERE ParentId = :c.Id]);
    }

    @isTest
    static void testEscalate_MixedBatch() {
        Case c1 = createCase('New', false, 'Low');
        Case c2 = createCase('New', false, 'Medium');
        Case escalated = createCase('Escalated', true, 'High');

        Test.startTest();
        List<CaseEscalation.Response> responses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>{
                buildRequest(c1.Id, 'reason one'),
                buildRequest('INVALID', 'reason'),
                buildRequest(escalated.Id, 'reason'),
                buildRequest(c2.Id, 'reason two'),
                buildRequest(c2.Id, '')
            }
        );
        Test.stopTest();

        Assert.areEqual(5, responses.size());
        Assert.isTrue(responses[0].success);
        Assert.isFalse(responses[1].success);
        Assert.isFalse(responses[2].success);
        Assert.isTrue(responses[3].success);
        Assert.isFalse(responses[4].success);

        Map<Id, Case> updated = new Map<Id, Case>([
            SELECT Status, IsEscalated FROM Case WHERE Id IN (:c1.Id, :c2.Id)
        ]);
        Assert.isTrue(updated.get(c1.Id).IsEscalated);
        Assert.isTrue(updated.get(c2.Id).IsEscalated);
    }

    @isTest
    static void testEscalate_EmptyAndNullRequests() {
        Test.startTest();
        List<CaseEscalation.Response> emptyResponses = CaseEscalation.escalateCase(
            new List<CaseEscalation.Request>()
        );
        List<CaseEscalation.Response> nullResponses = CaseEscalation.escalateCase(null);
        Test.stopTest();

        Assert.isTrue(emptyResponses.isEmpty());
        Assert.isTrue(nullResponses.isEmpty());
    }

    private static CaseEscalation.Request buildRequest(String caseId, String reason) {
        CaseEscalation.Request req = new CaseEscalation.Request();
        req.caseId = caseId;
        req.reasonToEscalate = reason;
        return req;
    }

    private static Case createCase(String status, Boolean isEscalated, String priority) {
        Case c = new Case(
            Subject = 'Escalation test',
            Status = status,
            Priority = priority,
            IsEscalated = isEscalated
        );
        insert c;
        return c;
    }
}
