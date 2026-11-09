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
            label = 'Found customer information'
            description = 'Full information about a found customer by provided search term'
        )
        public String output;
    }

    @InvocableMethod(
        label = 'Find customer by its name'
        description = 'Provides searching particular customer by its name (full or partial)'
    )
    public static List<Response> getCustomerInfo(List<Request> requests){
        List<Response> responses = new List<Response>();

        try {
            List<Contact> contacts = queryContactsBySearchTerms(requests);

            for (Integer i = 0; i < requests.size(); i++) {
                Request req = requests[i];
                Integer requestNum = i + 1;

                if (req == null || String.isBlank(req.searchTerm)) {
                    addResponseOutputToList(
                        responses, 
                        '#' + requestNum + ' : No search term was provided'
                    );
                    continue;
                }

                List<Contact> matchedForThisRequest = selectContactsByNameTermFromList(contacts, req.searchTerm);

                String resultString = '#' + requestNum + ' : ' + buildOutputStringFromContacts(matchedForThisRequest);
                addResponseOutputToList(responses, resultString);
            }

        } catch (Exception ex) {
            responses.clear();
            for (Integer i = 1; i <= requests.size(); i++){
                String output = 'Unexpected error occured when processing request #' + i + '. Please try again later';
                addResponseOutputToList(responses, output);
            }
            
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

    private static void addResponseOutputToList(
        List<Response> existingResponses, String output){
        Response response = new Response();
        response.output = output;
        existingResponses.add(response);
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

    private static String buildOutputStringFromContacts(List<Contact> contacts){
        if (contacts == null || contacts.isEmpty()){
            return 'No matching contacts found';
        } 
        
        String output = '';
        if (contacts.size() == 1){
            output += parseContactInfo(contacts[0]);
        } else if (contacts.size() > 1){
            output += 'Found more than one contact matching your search term(s):\n';
            for (Contact con : contacts){
                output += parseContactInfo(con);
            }
        }

        return output;
    }

    private static String parseContactInfo(Contact con){
        if (con == null) return '';

        return (!String.isBlank(con.Id) ? ('ID: ' + con.Id + ', ') : '') + 
                (!String.isBlank(con.FirstName) ? ('First name: ' + con.FirstName.trim() + ', ') : '') + 
                (!String.isBlank(con.LastName) ? ('Last name: ' + con.LastName.trim() + ', ') : '') +
                (!String.isBlank(con.Email) ? ('Email: ' + con.Email.trim() + ', ') : '') +
                (!String.isBlank(con.Phone) ? ('Phone: ' + con.Phone.trim() + ', ') : '') +
                ((con.Account != null && !String.isBlank(con.Account.Name)) ? ('Account Name : ' + con.Account.Name.trim() + ', ') : '') + '\n';    
    }
}