public with sharing class CaseEscalation {
    public class Request {
        @InvocableVariable(
            label = 'Case ID'
            description = 'Target Case ID'
        )
        public String caseId;

        @InvocableVariable(
            label = 'Escalation reason'
            description = 'Text content of the reason why case should be escalated'
        )
        public String reasonToEscalate;
    }

    public class Response {
        @InvocableVariable(
            label = 'Success'
            description = 'Indicates if the operation succeeded'
        )
        public Boolean success;

        @InvocableVariable(
            label = 'Case ID'
            description = 'ID of the target Case'
        )
        public Id caseId;

        @InvocableVariable(
            label = 'Case escalation note ID'
            description = 'Created note holding the reason of the case escalation'
        )
        public Id escalationNoteId;

        @InvocableVariable(
            label = 'Error Message'
            description = 'Details if the operation failed'
        )
        public String errorMessage;
    }

    @InvocableMethod(
        label = 'Escalate Case'
        description = 'Escalate and raise priority of the specified Case'
    )
    public static List<Response> escalateCase(List<Request> requests){
        List<Response> responses = createPreparedResponseList(requests);
        validateInputParams(requests, responses);
        Set<Id> caseIds = createCaseIdsSet(requests, responses);
        List<Case> existingCases = getExistingCases(caseIds);
        List<Case> validatedCases = validateExistingCases(existingCases, responses);

        addEscalationNotesToCases(validatedCases, requests, responses);
        updateCaseState(responses);

        clearErrorCaseNotes(responses);  
        return responses;
    }

    private static void validateInputParams(List<Request> requests, List<Response> responses){
        if (requests == null || responses == null) return;

        Set<Id> uniqueCaseIds = new Set<Id>();
        for (Integer i = 0; i < requests.size(); i++){
            Request request = requests[i];

            if (request == null || String.isBlank(request.caseId)){
                pushErrorResponse(responses[i], 'Provided Case ID is empty');
                continue;
            }

            Id caseIdToAdd;           
            try {
                caseIdToAdd = (Id)(request.caseId.trim());
            } catch (StringException ex) {
                pushErrorResponse(
                    responses[i], 
                    'Invalid ID format provided : ' + request.caseId
                );
                continue;
            }

            if (!caseIdToAdd.getSobjectType().equals(Case.getSObjectType())){
                pushErrorResponse(
                    responses[i], 
                    'Provided ID is not a Case record : ' + request.caseId
                );
                continue;
            }

            responses[i].caseId = caseIdToAdd;

            if (isBlankText(request.reasonToEscalate)){
                pushErrorResponse(
                    responses[i], 
                    'Inputted case escalate reason is empty'
                );
                continue;
            }

            if (!uniqueCaseIds.add(caseIdToAdd)){
                pushErrorResponse(responses[i], 'Duplicate Case ID in the request');
            }
        }
    }

    private static List<Response> createPreparedResponseList(List<Request> requests){
        List<Response> responses = new List<Response>();
        if (requests == null || requests.isEmpty()) {
            return responses;
        }

        for (Request request : requests){
            responses.add(new Response());
        }

        return responses;
    }

    private static Set<Id> createCaseIdsSet(List<Request> requests, List<Response> responses){
        Set<Id> caseIds = new Set<Id>();
        if (requests == null) return caseIds;

        for (Integer i = 0; i < requests.size(); i++){
            if (responses[i].success == false) continue;
            caseIds.add((Id)(requests[i].caseId.trim()));
        }

        return caseIds;
    }

    private static List<Case> getExistingCases(Set<Id> caseIds){
        if (caseIds == null || caseIds.isEmpty()) {
           return new List<Case>();
        }

        return [
            SELECT Id, Priority, Status, IsEscalated, IsClosed 
            FROM Case
            WHERE Id IN :caseIds
            WITH USER_MODE
        ];

    }

    private static List<Case> validateExistingCases(
        List<Case> cases, List<Response> responses){
        
        if (responses == null || cases == null) {
            return new List<Case>();
        }

        Map<Id, Case> casesMap = new Map<Id, Case>(cases);

        for (Integer i = 0; i < responses.size(); i++){
            Response response = responses[i];
            if (response.success == false) continue;

            Id caseId = response.caseId;
            
            if (!casesMap.containsKey(caseId)){
                pushErrorResponse(
                    response, 
                    'Case was not found or you haven\'t got sufficient permissions to view it'
                );
                continue;
            }

            Case caseToValidate = casesMap.get(caseId);

            if (caseToValidate.IsEscalated || caseToValidate.Status == 'Escalated') {
                pushErrorResponse(
                    response, 
                    'Requested Case has already been escalated'
                );
                casesMap.remove(caseToValidate.Id);
                continue;
            }

            if (caseToValidate.IsClosed) {
                pushErrorResponse(
                    response, 
                    'Requested case is closed and can\'t be escalated'
                );
                casesMap.remove(caseToValidate.Id);
            }
        }

        return casesMap.values();
    }

    private static void addEscalationNotesToCases(
        List<Case> cases, List<Request> requests, List<Response> responses
    ){
        if (cases == null || cases.isEmpty() || 
            requests == null || requests.isEmpty() || 
            responses == null || responses.isEmpty()) return;

        List<CaseComment> caseComments = new List<CaseComment>();
        List<Integer> requestIndexes = new List<Integer>();

        for (Integer i = 0; i < requests.size(); i++){
            if (responses[i].success == false) continue;

            CaseComment comment = new CaseComment(
                ParentId = responses[i].caseId,
                CommentBody = requests[i].reasonToEscalate
            );

            caseComments.add(comment);
            requestIndexes.add(i);
        }

        Database.SaveResult[] results = Database.insert(caseComments, false, AccessLevel.USER_MODE);
        for (Integer i = 0; i < results.size(); i++){
            Database.SaveResult result = results[i];
            Integer requestIndex = requestIndexes[i];
            if (result.isSuccess()){
                responses[requestIndex].escalationNoteId = result.getId();
            } else {
                String errorMessage = 'Escalation failed: Unable to create escalation reason note. Errors: \n';
                for (Database.Error error : result.getErrors()){
                    errorMessage += error.getMessage().abbreviate(500) + '\n';
                }
                pushErrorResponse(responses[requestIndex], errorMessage);
            }
        }
    }

    private static void updateCaseState(List<Response> responses){
        if (responses == null || responses.isEmpty()) return;

        List<Case> casesToUpdate = new List<Case>();
        List<Response> responsesToUpdate = new List<Response>();
        for (Response response : responses){
            if (response.success == false || response.escalationNoteId == null) continue;

            casesToUpdate.add(new Case(
                Id = response.caseId,
                Status = 'Escalated',
                IsEscalated = true,
                Priority = 'High'
            ));
            responsesToUpdate.add(response);
        }

        if (casesToUpdate.isEmpty()) return;

        Database.SaveResult[] results = Database.update(casesToUpdate, false, AccessLevel.USER_MODE);
        for (Integer i = 0; i < results.size(); i++){
            Database.SaveResult result = results[i];
            Response response = responsesToUpdate[i];
            if (result.isSuccess()){
                response.success = true;
            } else {
                String errorMessage = 'Escalation failed: Unable to update case state. Error: \n';
                for (Database.Error error : result.getErrors()){
                    errorMessage += error.getMessage().abbreviate(500) + '\n';
                }
                pushErrorResponse(response, errorMessage);
            }
        }
    }

    private static void clearErrorCaseNotes(List<Response> responses){
        List<CaseComment> commentsToDelete = new List<CaseComment>();
        for (Response response : responses){
            Id noteId = response.escalationNoteId;
            if (!(noteId != null && response.success == false)) {
                continue;
            }

            response.escalationNoteId = null;
            commentsToDelete.add(new CaseComment(Id = noteId));
        }

        if (commentsToDelete.isEmpty()){
            return;
        }

        Database.DeleteResult[] results = Database.delete(commentsToDelete, false, AccessLevel.USER_MODE);
        String logMessage = '[CaseEscalation.clearErrorCaseNotes Error] : unable to delete notes. IDs : ';
        Integer recordsErrorCounter = 0;
        for (Database.DeleteResult result : results){
            if (!result.isSuccess()){
                logMessage += result.getId() + ' ';
                recordsErrorCounter++;
            }
        }

        if (recordsErrorCounter > 0){
            System.debug(LoggingLevel.WARN, logMessage);
        }
    }

    private static Boolean isBlankText(String text){
        return String.isBlank(text) ||
            String.isBlank(text.replaceAll('[\\s\\u00A0\\u200B\\u200C\\u200D\\uFEFF]', ''));
    }

    private static void pushErrorResponse(Response response, String errorMessage){
        if (response == null) return;

        response.success = false;
        response.errorMessage = errorMessage;
    }
}