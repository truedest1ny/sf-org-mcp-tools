public with sharing class CustomerSummary {
    public class Request {
        @InvocableVariable(
            label = 'Search Term'
            description = 'Name (full or partial) to use for finding the customer'
        )
        public String searchTerm;
    }

    public class Response {
        @InvocableVariable(
            label = 'Success'
            description = 'Indicates if the operation succeeded'
        )
        public Boolean success;

        @InvocableVariable(
            label = 'Found contact(s)'
            description = 'Holds main information of contacts which name matches inputted search term'
        )
        public List<ContactDto> contacts;

        @InvocableVariable(
            label = 'Response message'
            description = 'If the operation failed, holds error desctiption; response details otherwise'
        )
        public String message;
    }

    public class ContactDto {
        private Id id {get; set;}
        private String firstName {get; set;}
        private String lastName {get; set;}
        private String email {get; set;}
        private String phone {get; set;}
        private String accountName {get; set;}
    }

    private static final Integer RESPONSE_RECORDS_SIZE = 20;

    @InvocableMethod(
        label = 'Find customer by its name'
        description = 'Provides searching particular customer by its name (full or partial)'
    )
    public static List<Response> getCustomerInfo(List<Request> requests){
        List<Response> responses = createPreparedResponseList(requests);
        List<Contact> foundContacts = new List<Contact>();
        try {
            foundContacts = queryContactsBySearchTerms(requests);
        } catch (QueryException ex) {
            for (Integer i = 0; i < requests.size(); i++) {
                pushErrorResponse(responses[i], 'Unexpected error while querying data occured');
            }
            return responses;
        }
        
        for (Integer i = 0; i < requests.size(); i++) {
            if (requests[i] == null || isBlankText(requests[i].searchTerm)) {
                pushErrorResponse(responses[i], 'No search term was provided');
                continue;
            }

            List<Contact> matchedForThisRequest = selectContactsByNameTermFromList(foundContacts, requests[i].searchTerm);
            List<ContactDto> contactDtos = new List<ContactDto>();
            for (Integer j = 0; j < matchedForThisRequest.size(); j++){
                if (j >= RESPONSE_RECORDS_SIZE) {
                    responses[i].message = 
                    'Selected a large number of contacts (' + matchedForThisRequest.size() + '). The response has been truncated to ' 
                    + RESPONSE_RECORDS_SIZE + 
                    ' records. Please clarify the request';

                    break;
                }
                 
                contactDtos.add(mapContactToDto(matchedForThisRequest[j]));
            }

            responses[i].success = true;
            responses[i].contacts = contactDtos;
        }

        return responses;
    }

    private static List<Contact> queryContactsBySearchTerms(List<Request> requests){
        List<String> searchClauses = new List<String>();
        Map<String, Object> bindVariables = new Map<String, Object>();

        for (Integer i = 0; i < requests.size(); i++){
            Request req = requests[i];
            if (req != null && String.isNotBlank(req.searchTerm)) {
                String bindKey = 'bind' + i;
                searchClauses.add('Name LIKE :' + bindKey);
                bindVariables.put(bindKey, '%' + req.searchTerm.trim() + '%');
            }
        }

        if (searchClauses.isEmpty()){
            return new List<Contact>();
        }

        String soql = buildSoqlQuery(searchClauses);
        return Database.queryWithBinds(soql, bindVariables, AccessLevel.USER_MODE);
    }

    private static String buildSoqlQuery(List<String> searchClauses){
        return 'SELECT Id, FirstName, LastName, Email, Account.Name, Phone ' + 
                'FROM Contact ' + 
                'WHERE ' + String.join(searchClauses, ' OR ');
    }

    private static List<Contact> selectContactsByNameTermFromList(List<Contact> contacts, String term){
        List<Contact> matched = new List<Contact>();
        if (String.isBlank(term)) return matched;
                
        for (Contact con : contacts) {
            String fullName = 
                ((con.FirstName != null ? con.FirstName : '') + ' ' + (con.LastName != null ? con.LastName : '')).toLowerCase();
            if (fullName.contains(term.trim().toLowerCase())) {
                matched.add(con);
            }
        }

        return matched;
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

    private static ContactDto mapContactToDto(Contact con){
        ContactDto dto = new ContactDto();
        if (con == null) return dto;

        dto.id = con.Id;
        if (!String.isBlank(con.FirstName)) dto.firstName = con.FirstName.trim();
        if (!String.isBlank(con.LastName)) dto.lastName = con.LastName.trim();
        if (!String.isBlank(con.Email)) dto.email = con.email.trim();
        if (!String.isBlank(con.Phone)) dto.phone = con.Phone.trim();
        if (con.Account != null && !String.isBlank(con.Account.Name)) dto.accountName = con.Account.Name.trim();
        
        return dto;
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