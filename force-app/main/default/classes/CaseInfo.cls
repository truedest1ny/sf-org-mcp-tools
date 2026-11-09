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
            label = 'Case information'
            description = 'Outputted case information'
        )
        public String output;
    }

    @InvocableMethod(
        label = 'Find case information'
        description = 'Provides searching particular case by its ID'
    )
    public static List<Response> getCaseInfo(List<Request> requests){
        List<Response> responses = createPreparedResponseList(requests);
        Set<Id> caseIds = createSetForValidatedCaseIds(requests, responses);

        try {
            List<Case> foundCases = getCasesByIds(caseIds);
            setCaseResultsToResponseOutputs(requests, responses, foundCases);
        } catch (Exception ex) {
            for (Integer i = 0; i < requests.size(); i++){
                if (String.isBlank(responses[i].output)){
                   responses[i].output = 
                    'Error occured while fetching case data with ID ' + requests[i].caseId; 
                }
            }
        }
     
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
                responses[i].output = 'Input is empty';
                continue;
            }
                
            try {
                Id caseId = (Id)request.caseId;
                caseIds.add(caseId);
            } catch (StringException ex) {
                responses[i].output = 
                    'Invalid ID for Case provided : ' + request.caseId;
            }
        }

        return caseIds;
    }

    private static List<Case> getCasesByIds(Set<Id> ids){
        return [
            SELECT Id, CreatedDate, Description, CaseNumber, Subject, Priority, Status,
                (SELECT Id, Subject, TextBody, Incoming, MessageDate, Status 
                FROM EmailMessages 
                ORDER BY MessageDate DESC 
                LIMIT 5)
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
            if (!String.isBlank(responses[i].output)) continue;

            Request request = requests[i];
            if (request == null || String.isBlank(request.caseId)) continue;

            String inputtedId = request.caseId;
            Case caseInMap = casesMap.get((Id)inputtedId);

            if (caseInMap == null){
                responses[i].output = 'Case was not found by ID ' + inputtedId;
                continue; 
            }

            responses[i].output = parseCaseInfo(caseInMap);
        }
    }

    private static String parseCaseInfo(Case caseToParse){
        if (caseToParse == null) return '';
    
        String caseContent = 
                (!String.isBlank(caseToParse.Id) ? ('ID: ' + caseToParse.Id + ', ') : '') + 
                (caseToParse.CreatedDate != null ? ('Created Date: ' + caseToParse.CreatedDate + ', ') : '') + 
                (!String.isBlank(caseToParse.Description) ? ('Description: ' + caseToParse.Description.trim() + ', ') : '') +
                (!String.isBlank(caseToParse.CaseNumber) ? ('Case Number: ' + caseToParse.CaseNumber.trim() + ', ') : '') +
                (!String.isBlank(caseToParse.Subject) ? ('Subject: ' + caseToParse.Subject.trim() + ', ') : '') +
                (!String.isBlank(caseToParse.Priority) ? ('Priority: ' + caseToParse.Priority.trim() + ', ') : '') +
                (!String.isBlank(caseToParse.Status) ? ('Status: ' + caseToParse.Status.trim() + ', ') : '') + '\n';

        for (EmailMessage emailMessage : caseToParse.EmailMessages){
            caseContent += (emailMessage.MessageDate != null ? ('Message Date: ' + emailMessage.MessageDate + ', ') : '') + 
                (!String.isBlank(emailMessage.Subject) ? ('Subject: ' + emailMessage.Subject.trim() + ', ') : '') +
                (!String.isBlank(emailMessage.TextBody) ? ('Text Body: ' + emailMessage.TextBody.trim() + ', ') : '') +
                (emailMessage.Incoming != null ? ('Incoming: ' + emailMessage.Incoming + ', ') : '') +
                (!String.isBlank(emailMessage.Status) ? ('Status: ' + emailMessage.Status.trim() + ', ') : '') + '\n';
        }

        return caseContent;
    }
}