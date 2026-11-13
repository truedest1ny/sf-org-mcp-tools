public with sharing class CaseInfo {
    public class Request {
        @InvocableVariable(
            label = 'Case ID'
            description = 'Case ID to get full Case information'
        )
        public String caseId;
    }

    public class Response {
        @InvocableVariable(
            label = 'Success'
            description = 'Indicates if the operation succeeded'
        )
        public Boolean success;

        @InvocableVariable(
            label = 'Found case'
            description = 'Holds found by ID case information'
        )
        public CaseDto foundCase;

        @InvocableVariable(
            label = 'Response message'
            description = 'If the operation failed, holds error desctiption; response details otherwise'
        )
        public String message;
    }

    public class CaseDto {
        private Id id {get; set;}
        private String createdAt {get; set;}
        private String caseNumber {get; set;}
        private String subject {get; set;}
        private String description {get; set;}
        private String priority {get; set;}
        private String status {get; set;}
        private List<CaseCommentDto> comments {get; set;}
    }

    public class CaseCommentDto {
        private Id id {get; set;}
        private String createdAt {get; set;}
        private String body {get; set;}
        private Boolean isPublished {get; set;}
    }

    @InvocableMethod(
        label = 'Find case information'
        description = 'Provides searching particular case by its ID'
    )
    public static List<Response> getCaseInfo(List<Request> requests){
        List<Response> responses = createPreparedResponseList(requests);
        Set<Id> caseIds = createSetForValidatedCaseIds(requests, responses);

        List<Case> foundCases = new List<Case>();
        try {
            foundCases = getCasesByIds(caseIds);
        } catch (Exception ex) {
            if (requests == null) return responses;

            for (Integer i = 0; i < requests.size(); i++){
                Response response = responses[i];
                if (response.success != false) {
                    pushErrorResponse(
                        response, 
                        'Error occured while fetching case data with ID ' + requests[i].caseId);
                }
            }
        }

        setCaseResultsToResponseOutputs(requests, responses, foundCases);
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
        if (requests == null) return caseIds;
        
        for (Integer i = 0; i < requests.size(); i++){
            Request request = requests[i];

            Id caseId = validateCaseId(request, responses[i]);

            if (caseId != null){
                caseIds.add(caseId);
            }
        }
        return caseIds;
    }

    private static Id validateCaseId(Request request, Response response){
        if (request == null) return null;

        String requestCaseId = request.caseId;
        if (isBlankText(requestCaseId)){
            pushErrorResponse(response, 'Inputted ID is missing');
            return null;
        }

        Id formattedCaseId;

        try {
            formattedCaseId = (Id)(requestCaseId.trim());
        } catch (StringException ex) {
            pushErrorResponse(
                response, 'Invalid ID format provided : ' + requestCaseId);
            return null;
        }

        if (formattedCaseId.getSobjectType() != Case.getSObjectType()){
            pushErrorResponse(
                response, 'Provided ID doesn\'t belong to Case object : ' + requestCaseId);
            return null;
        }

        return formattedCaseId;
    }

    private static List<Case> getCasesByIds(Set<Id> ids){
        return [
            SELECT Id, CreatedDate, Description, CaseNumber, Subject, Priority, Status,
                (SELECT CommentBody, CreatedDate, IsPublished
                FROM CaseComments 
                ORDER BY CreatedDate DESC 
                LIMIT 10)
            FROM Case
            WHERE Id IN :ids
            WITH USER_MODE
            ORDER BY Priority DESC
        ];
    }

    private static void setCaseResultsToResponseOutputs(
        List<Request> requests, List<Response> responses, List<Case> foundCases){

        Map<Id, Case> casesMap = new Map<Id, Case>(foundCases);
            
        for (Integer i = 0; i < requests.size(); i++){
            Response response = responses[i];
            if (response.success == false) continue;

            Request request = requests[i];
            if (request == null || isBlankText(request.caseId)) continue;

            String inputtedId = request.caseId;
            Case caseInMap = casesMap.get((Id)(inputtedId.trim()));

            if (caseInMap == null){
                pushErrorResponse(
                    response, 
                    'Case was not found or you haven\'t got access to this record. ID: ' + inputtedId);
                continue; 
            }

            response.success = true;
            response.foundCase = mapCaseToDto(caseInMap);
        }
    }

    private static CaseDto mapCaseToDto(Case caseToMap){
        CaseDto caseDto = new CaseDto();
        if (caseToMap == null) return caseDto;

        caseDto.id = caseToMap.Id;
        caseDto.createdAt = 
            caseToMap.CreatedDate != null ? caseToMap.CreatedDate.format('yyyy-MM-dd HH:mm:ss') : null;
        caseDto.description = !String.isBlank(caseToMap.Description) ? caseToMap.Description : null;
        caseDto.caseNumber = !String.isBlank(caseToMap.CaseNumber) ? caseToMap.CaseNumber : null;
        caseDto.subject = !String.isBlank(caseToMap.Subject) ? caseToMap.Subject : null;
        caseDto.priority = !String.isBlank(caseToMap.Priority) ? caseToMap.Priority : null;
        caseDto.status = !String.isBlank(caseToMap.Status) ? caseToMap.Status : null;

        List<CaseCommentDto> commentDtos = new List<CaseCommentDto>();
        for (CaseComment comment : caseToMap.CaseComments){     
            commentDtos.add(mapCaseCommentToDto(comment));
        }

        caseDto.comments = commentDtos;

        return caseDto;
    }

    private static CaseCommentDto mapCaseCommentToDto(CaseComment comment){
        CaseCommentDto commentDto = new CaseCommentDto();
        if (comment == null) return commentDto;

        commentDto.id = comment.id;
        commentDto.createdAt = 
            comment.CreatedDate != null ? comment.CreatedDate.format('yyyy-MM-dd HH:mm:ss') : null;
        commentDto.body = !String.isBlank(comment.CommentBody) ? comment.CommentBody : 'No comment body provided';
        commentDto.isPublished = comment.IsPublished;

        return commentDto;
    }

    private static Boolean isBlankText(String text){
        return String.isBlank(text) ||
            String.isBlank(text.replaceAll('[\\s\\u00A0\\u200B\\u200C\\u200D\\uFEFF]', ''));
    }

    private static void pushErrorResponse(Response response, String errorMessage){
        if (response == null) return;

        response.success = false;
        response.message = errorMessage;
    }
}