@isTest
private class CaseInfoTest {

    @testSetup
    static void setupTestData() {
        // Создаем тестовый кейс
        Case testCase = new Case(
            Subject = 'Test Case for Info',
            Description = 'Detailed description of the issue',
            Priority = 'High',
            Status = 'New'
        );
        insert testCase;

        // Добавляем к нему комментарий для проверки маппинга CaseComments
        CaseComment comment = new CaseComment(
            ParentId = testCase.Id,
            CommentBody = 'This is a test comment body.'
        );
        insert comment;

        // Создаем другой объект (Account) для проверки валидации типа ID
        Account testAcc = new Account(Name = 'Test Account');
        insert testAcc;
    }

    @isTest
    static void testGetCaseInfo_Success() {
        Case c = [SELECT Id, CaseNumber FROM Case LIMIT 1];

        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = c.Id;

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size(), 'Should return one response');
        Assert.isTrue(responses[0].success, 'Operation should be successful');
        Assert.isNull(responses[0].message, 'Message should be null on success');
        
        // Проверяем данные в DTO
        CaseInfo.CaseDto caseDto = responses[0].foundCase;
        Assert.isNotNull(caseDto, 'Found case DTO should not be null');
        Assert.areEqual(c.Id, caseDto.id, 'Case ID should match');
        Assert.areEqual(c.CaseNumber, caseDto.caseNumber, 'Case Number should match');
        Assert.areEqual('Test Case for Info', caseDto.subject, 'Subject should match');
        Assert.areEqual('High', caseDto.priority, 'Priority should match');
        
        // Проверяем комментарии
        Assert.isNotNull(caseDto.comments, 'Comments list should not be null');
        Assert.areEqual(1, caseDto.comments.size(), 'Should have exactly 1 comment');
        Assert.areEqual('This is a test comment body.', caseDto.comments[0].body);
    }

    @isTest
    static void testGetCaseInfo_EmptyId() {
        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = '';

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].message.contains('missing'), 'Should indicate missing ID');
    }

    @isTest
    static void testGetCaseInfo_InvalidIdFormat() {
        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = 'InvalidIdString';

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].message.startsWith('Invalid ID format provided'), 'Should flag invalid format');
    }

    @isTest
    static void testGetCaseInfo_WrongSObjectType() {
        Account acc = [SELECT Id FROM Account LIMIT 1];

        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = acc.Id; // Передаем ID аккаунта вместо кейса

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].message.contains('doesn\'t belong to Case object'), 'Should flag wrong SObject type');
    }

    @isTest
    static void testGetCaseInfo_CaseNotFound() {
        Id fakeCaseId = '500000000000000AAA';

        CaseInfo.Request req = new CaseInfo.Request();
        req.caseId = fakeCaseId;

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>{ req };

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(1, responses.size());
        Assert.isFalse(responses[0].success);
        Assert.isTrue(responses[0].message.contains('Case was not found'), 'Should indicate case not found');
    }

    @isTest
    static void testGetCaseInfo_BulkAndMixed() {
        Case c = [SELECT Id FROM Case LIMIT 1];
        Account acc = [SELECT Id FROM Account LIMIT 1];
        Id fakeCaseId = '500000000000000AAA';

        List<CaseInfo.Request> requests = new List<CaseInfo.Request>();

        // 1. Успешный запрос
        CaseInfo.Request req1 = new CaseInfo.Request();
        req1.caseId = c.Id;
        requests.add(req1);

        // 2. Неверный формат ID
        CaseInfo.Request req2 = new CaseInfo.Request();
        req2.caseId = 'BadId';
        requests.add(req2);

        // 3. Неверный объект (Account)
        CaseInfo.Request req3 = new CaseInfo.Request();
        req3.caseId = acc.Id;
        requests.add(req3);

        // 4. Несуществующий ID
        CaseInfo.Request req4 = new CaseInfo.Request();
        req4.caseId = fakeCaseId;
        requests.add(req4);

        Test.startTest();
        List<CaseInfo.Response> responses = CaseInfo.getCaseInfo(requests);
        Test.stopTest();

        Assert.areEqual(4, responses.size(), 'Should return 4 responses matching input size');
        
        // Проверяем результаты батча
        Assert.isTrue(responses[0].success, 'First request should succeed');
        Assert.isNotNull(responses[0].foundCase);

        Assert.isFalse(responses[1].success, 'Second request should fail');
        Assert.isFalse(responses[2].success, 'Third request should fail');
        Assert.isFalse(responses[3].success, 'Fourth request should fail');
    }
}