public with sharing class NoteToCase {
    public class Request {
        @InvocableVariable(
            label = 'Case ID'
            description = 'Target Case ID'
        )
        public String caseId;

        @InvocableVariable(
            label = 'Note Text'
            description = 'Text content of the comment'
        )
        public String note;
    }

    public class Response {
        @InvocableVariable(
            label = 'Success'
            description = 'Indicates if the operation succeeded'
        )
        public Boolean success;

        @InvocableVariable(
            label = 'Comment ID'
            description = 'ID of the created Case Comment'
        )
        public Id commentId;

        @InvocableVariable(
            label = 'Case ID'
            description = 'ID of the target Case'
        )
        public Id caseId;

        @InvocableVariable(
            label = 'Response message'
            description = 'If the operation failed, holds error desctiption; response details otherwise'
        )
        public String message;
    }

    @InvocableMethod(
        label = 'Add Note to Case'
        description = 'Adds a comment/note to the specified Case'
    )
    public static List<Response> addNoteToCase(List<Request> requests){
        List<Response> responses = createPreparedResponseList(requests);
        validateInputParams(requests, responses);
        Set<Id> inputtedCaseIds = createCaseIdsSet(requests, responses);
        Set<Id> existingCaseIds = getExistingCaseIds(inputtedCaseIds);

        pushCommentsToDatabase(requests, responses, existingCaseIds);
        
        return responses;
    }

    private static void validateInputParams(List<Request> requests, List<Response> responses){
        if (requests == null || responses == null) return;

        for (Integer i = 0; i < requests.size(); i++){
            Request request = requests[i];
            Response response = responses[i];

            if (request == null || String.isBlank(request.caseId)){
                pushErrorResponse(response, 'Provided Case ID is empty');
                continue;
            }
            
            if (String.isBlank(request.note)){
                pushErrorResponse(response, 'Inputted note text is empty');
                continue;
            }

            Id caseIdToAdd;           
            try {
                caseIdToAdd = (Id)(request.caseId.trim());
                responses[i].caseId = caseIdToAdd;
            } catch (StringException ex) {
                pushErrorResponse(response, 'Invalid ID format provided : ' + request.caseId);
                continue;
            }

            if (!caseIdToAdd.getSobjectType().equals(Case.getSObjectType())){
                pushErrorResponse(response, 'Provided ID is not a Case record : ' + request.caseId);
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

    private static Set<Id> getExistingCaseIds(Set<Id> caseIds){
        if (caseIds == null || caseIds.isEmpty()) {
           return new Set<Id>();
        }

        List<Case> cases = [
            SELECT Id 
            FROM Case
            WHERE Id IN :caseIds
            WITH USER_MODE
        ];

        return new Map<Id, Case>(cases).keySet();
    }

    private static void pushCommentsToDatabase(
            List<Request> requests, List<Response> responses, Set<Id> existingCaseIds){

        List<CaseComment> comments = new List<CaseComment>();
        List<Integer> commentToRequestIndexList = new List<Integer>();

        for (Integer i = 0; i < requests.size(); i++){
            if (responses[i].success == false) continue;

            Request request = requests[i];
            Response response = responses[i];
            Id noteParentId = responses[i].caseId;
            if (!existingCaseIds.contains(noteParentId)){
                pushErrorResponse(
                    response, 
                    'Case was not found or you haven\'t got sufficient permission to view record. ID: ' + 
                    noteParentId
                );
                continue;
            }

            CaseComment comment = new CaseComment(
                ParentId = noteParentId,
                CommentBody = request.note.trim()
            );

            comments.add(comment);
            commentToRequestIndexList.add(i);
        }

        if (!comments.isEmpty()){
            Database.SaveResult[] saveResults = Database.insert(comments, false, AccessLevel.USER_MODE);
            parseSaveResultsToResponse(
                saveResults, commentToRequestIndexList, requests, responses);
        }
    }

    private static void parseSaveResultsToResponse(
        Database.SaveResult[] saveResults, 
        List<Integer> commentToRequestIndexList, 
        List<Request> requests,
        List<Response> responses){
        
        for (Integer i = 0; i < saveResults.size(); i++){
            Database.SaveResult saveResult = saveResults[i];
            Integer requestIndex = commentToRequestIndexList[i];

            String responseMessage = '';
            if (saveResult.isSuccess()){
                responses[requestIndex].success = true;
                responses[requestIndex].commentId = saveResult.getId();
            } else {
                responseMessage = 'Error occurred while saving comment: \n';
                for (Database.Error error : saveResult.getErrors()){
                    responseMessage += error.getMessage().abbreviate(500) + ',\n';
                }
                pushErrorResponse(responses[requestIndex], responseMessage);
            } 
        }
    }

    public static void pushErrorResponse(Response response, String errorMessage){
        if (response == null) return;

        response.success = false;
        response.message = errorMessage;
    }
}