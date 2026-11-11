public with sharing class NoteToCase {
    public class Request {
        @InvocableVariable(
            label = 'Case ID'
            description = 'Case ID to add note'
        )
        public String caseId;

        @InvocableVariable(
            label = 'Note to Case'
            description = 'Note to add to Case history'
        )
        public String note;
    }

    public class Response {
        @InvocableVariable(
            label = 'Operation result'
            description = 'Note adding result description'
        )
        public String result;
    }

    @InvocableMethod(
        label = 'Add note to Case history'
        description = 'Provides adding note to selected Case history'
    )
    public static List<Response> addNoteToCase(List<Request> requests){
        List<Response> responses = createPreparedResponseList(requests);
        Set<Id> inputtedCaseIds = createSetForValidatedCaseIds(requests, responses);
        Set<Id> existingCaseIds = getExistingCaseIds(inputtedCaseIds);

        pushCommentsToDatabase(requests, responses, existingCaseIds);
        
        return responses;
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

    private static Set<Id> createSetForValidatedCaseIds(List<Request> requests, List<Response> responses){
        Set<Id> caseIds = new Set<Id>();
        for (Integer i = 0; i < requests.size(); i++){
            Request request = requests[i];

            if (request == null || String.isBlank(request.caseId)){
                responses[i].result = 'Input is empty';
                continue;
            }
                
            try {
                Id caseId = (Id)request.caseId;
                caseIds.add(caseId);
            } catch (StringException ex) {
                responses[i].result = 
                    'Invalid ID for Case provided : ' + request.caseId;
            }
        }

        return caseIds;
    }

    private static Set<Id> getExistingCaseIds(Set<Id> caseIds){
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
            if (!String.isBlank(responses[i].result)) continue;

            Request request = requests[i];
            Id requestCaseId = (Id)request.caseId;
            if (!existingCaseIds.contains(requestCaseId)){
                responses[i].result = 'Case was not found by ID: ' + request.caseId;
                continue;
            }

            String requestNote = request.note;
            if (String.isBlank(requestNote)){
                responses[i].result = 'Inputted note is empty';
                continue;
            }

            CaseComment comment = new CaseComment(
                ParentId = requestCaseId,
                CommentBody = requestNote
            );

            comments.add(comment);
            commentToRequestIndexList.add(i);
        }

        if (!comments.isEmpty()){
            Database.SaveResult[] saveResults = Database.insert(comments, false, AccessLevel.USER_MODE);
            parseSaveResultsToResponse(saveResults, commentToRequestIndexList, responses);
        }
    }

    private static void parseSaveResultsToResponse(
        Database.SaveResult[] saveResults, 
        List<Integer> commentToRequestIndexList, 
        List<Response> responses){
        
        for (Integer j = 0; j < saveResults.size(); j++){
            Database.SaveResult saveResult = saveResults[j];
            Integer requestIndex = commentToRequestIndexList[j];

            String responseMessage = '';
            if (saveResult.isSuccess()){
                responseMessage = 'Comment added. ID: ' + saveResult.getId();
            } else {
                responseMessage = 'Error occured while saving comment: \n';
                for (Database.Error error : saveResult.getErrors()){
                    responseMessage += error.getMessage() + ',\n';
                }

            }
            responses[requestIndex].result = responseMessage;
        }
    }
}