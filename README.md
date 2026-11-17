# Brightwater Home Services MCP Server

A Salesforce-hosted MCP server that lets an AI agent work with Cases and Contacts **as a real Salesforce user**. The agent signs in through OAuth, every tool call runs with that user's permissions, and no shared integration user is involved.

## Contents

- [How it works](#how-it-works)
- [Tools](#tools)
- [Security model](#security-model)
- [What is in the repository](#what-is-in-the-repository)
- [Prerequisites](#prerequisites)
- [Deploy to an org](#deploy-to-an-org)
- [Connect a client](#connect-a-client)
- [Verify who you are signed in as](#verify-who-you-are-signed-in-as)
- [Test permissions](#test-permissions)
- [Run Apex tests](#run-apex-tests)
- [Troubleshooting](#troubleshooting)
- [Known limitations](#known-limitations)
- [Development](#development)

## How it works

```
MCP client (Claude Code, Agentforce Vibes, MCP Inspector)
   │  1. OAuth 2.0 Authorization Code + PKCE, user signs in in the browser
   ▼
External Client App "McpConnector"          (who may sign in, which scopes)
   │  2. access token bound to that user (JWT, named user)
   ▼
api.salesforce.com/platform/mcp/v1/d/<org>/develop/custom/BrightwaterHomeServices
   │  3. MCP server definition "BrightwaterHomeServices" (5 tools)
   ▼
Apex invocable classes / Flow              (run with sharing, in user mode)
   │  4. permissions come from the signed-in user
   ▼
Case, CaseComment, Contact, Account
```

Three separate layers decide what a user can do:

1. **External Client App policy** decides who may obtain a token (only users with the `BrightwaterHomeServices` permission set).
2. **Permission set** decides which classes, flows, objects and fields the user can use.
3. **Sharing** decides which records the user can see. Case is `Private` in the `mcp` test org (check your own org's default), so a user only sees Cases they own or that are shared with them.

## Tools

| MCP tool                           | Backed by                              | Access        | Input                                    | What it does                                                                                       |
| ---------------------------------- | -------------------------------------- | ------------- | ---------------------------------------- | -------------------------------------------------------------------------------------------------- |
| `customerSummary`                  | Apex `CustomerSummary`                 | read-only     | `searchTerm`                             | Finds contacts by full or partial name (case-insensitive). Returns name, account, phone and email. |
| `caseInfo`                         | Apex `CaseInfo`                        | read-only     | `caseId`                                 | Returns one Case with its fields and the latest comments.                                          |
| `getContactRelatedCases`           | Flow `GetContactRelatedCases`          | read-only     | `contactId`                              | Returns a text summary of the Contact's open Cases.                                                |
| `noteToCase`                       | Apex `NoteToCase`                      | writes        | `caseId`, `note`                         | Adds a `CaseComment` to a Case.                                                                    |
| `CaseEscalationapex_CaseEscalation` | Apex `CaseEscalation`                  | writes        | `caseId`, `reasonToEscalate`             | Sets Status to `Escalated`, Priority to `High`, `IsEscalated` to true and adds a reason comment.   |

All Apex tools accept a list of requests and return one response per request in the same order. A failure of one request does not affect the others.

### Response shape

| Tool                     | Output fields                                                  |
| ------------------------ | -------------------------------------------------------------- |
| `customerSummary`        | `success`, `message`, `contacts[]`                             |
| `caseInfo`               | `success`, `message`, `foundCase`                              |
| `noteToCase`             | `success`, `message`, `commentId`, `caseId`                    |
| `CaseEscalation...`      | `success`, `errorMessage`, `caseId`, `escalationNoteId`        |
| `getContactRelatedCases` | `casesSummaryText`, `hasMoreCases`, `statusMessage`            |

`CaseEscalation` still uses `errorMessage` while the other Apex tools use `message`.

### Behaviour and limits

- **`customerSummary`**: returns at most 20 contacts. When there are more, `success` stays `true` and `message` says the response was truncated and how many matched. Empty input, including whitespace-only and invisible Unicode characters, returns `success:false` with "No search term was provided". No matches returns `success:true` and an empty list. `%`, `_` and quotes are treated as literal text.
- **`caseInfo`**: accepts 15 and 18 character Ids, trims whitespace around the Id, and rejects Ids of other objects ("doesn't belong to Case object"). A Case the user cannot see returns "not found or you haven't got access". Returns the 10 newest comments.
- **`getContactRelatedCases`**: includes at most 10 Cases; `hasMoreCases` is true when there are more.
- **`noteToCase`**: trims the note. Notes over 4000 characters fail for that request only. Created comments are **not published** (`IsPublished = false`), so they are internal.
- **`CaseEscalation`**: rejects closed Cases and Cases that are already escalated, and rejects the same Case Id twice in one request. If updating the Case fails, the reason comment is deleted again.

## Security model

- Apex classes are declared `with sharing`. Queries use `WITH USER_MODE` or `AccessLevel.USER_MODE`, and DML uses `AccessLevel.USER_MODE`, so object permissions, field-level security and record sharing are enforced for the signed-in user.
- `GetContactRelatedCases` runs in `UserMode`.
- OAuth uses Authorization Code with PKCE. Client Credentials, JWT Bearer, Device and Token Exchange flows are disabled, so there is no shared "run as" user.
- Only scopes `Api`, `RefreshToken` and `MCP` are requested. `Full` is not used.
- Refresh tokens rotate and expire after 30 days of inactivity.
- The repository contains no secrets. The Consumer Key is not secret and is not stored in the metadata (see below).

### Permission set `BrightwaterHomeServices`

| Area         | Access                                                                                         |
| ------------ | ---------------------------------------------------------------------------------------------- |
| Apex classes | `CaseEscalation`, `CaseInfo`, `CustomerSummary`, `NoteToCase`                                  |
| Flow         | `GetContactRelatedCases`                                                                       |
| System       | `ApiEnabled`                                                                                   |
| Case         | Read and Edit. Editable fields: `Status`, `Priority`, `IsEscalated`. Other listed fields read. |
| CaseComment  | Create, Read, Edit, Delete                                                                     |
| Contact      | Read, with field-level read access to the fields the tools return                              |
| Account      | Read (object only, no field permissions)                                                       |

Things to review before using this in a production org:

- `CaseComment` Delete exists only so `CaseEscalation` can roll back its own note. It also lets the user delete any comment they can see.
- Edit on `Case.Status` also allows changing the status outside the tool.
- `customerSummary` returns `accountName`. The permission set has no field permissions on Account, so check that the name is returned for a restricted user. This has not been verified.

## What is in the repository

```
force-app/main/default/
├── classes/                       CaseEscalation, CaseInfo, CustomerSummary, NoteToCase
│   └── test/                      One test class per tool
├── flows/                         GetContactRelatedCases
├── mcpServerDefinitions/          BrightwaterHomeServices (the five tools above)
├── permissionsets/                BrightwaterHomeServices
├── externalClientApps/            McpConnector (header)
├── extlClntAppGlobalOauthSets/    callback URL, flows, PKCE, token settings
├── extlClntAppOauthSettings/      scopes
├── extlClntAppOauthPolicies/      permitted users, permission set, refresh token policy
├── extlClntAppOauthSecuritySettings/
└── extlClntAppPolicies/
.mcp.json                          example MCP client configuration
config/project-scratch-def.json    scratch org definition
```

### What is deliberately not in the metadata

| Value            | Why                                                                                   | Where to get it                                                           |
| ---------------- | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Consumer Key     | Generated by Salesforce on first deploy and different in every org                    | Setup → External Client App Manager → McpConnector → Consumer Key and Secret |
| `oauthLink`      | Links the settings to one org's app. Including it makes deploys to other orgs fail.   | Created by the platform                                                   |
| Consumer Secret  | Not needed, PKCE is used                                                              |                                                                           |

`contactEmail` in `McpConnector.eca-meta.xml` is a placeholder (`admin@example.com`). The platform requires a valid address, so replace it with the administrator's address.

## Prerequisites

- Salesforce CLI (`sf`) and an authorized org (`sf org login web --alias <alias>`).
- An org where Salesforce-hosted MCP servers are available. The server definition type (`McpServerDefinition`) must be supported, and the server must be activated in Setup. Activation steps are not covered here.
- API version 68.0 (`sfdx-project.json`).
- Permission to deploy metadata and to manage External Client Apps.
- Node.js only if you want the pre-commit formatting hook (see [Development](#development)).

## Deploy to an org

1. Validate first:

   ```bash
   sf project deploy start --dry-run --target-org <alias> \
     --source-dir force-app/main/default
   ```

2. Deploy:

   ```bash
   sf project deploy start --target-org <alias> \
     --source-dir force-app/main/default
   ```

   Deploy the External Client App files together. Every `extlClntApp*` file refers to `McpConnector`, so deploying one of them without the header fails with "Enter a valid parent external client app name".

3. In Setup, check **External Client App Manager → McpConnector**:
   - **OAuth Settings**: scopes `api`, `refresh_token`, `mcp_api`; Authorization Code and Credentials Flow enabled; PKCE required; Client Credentials, Device and JWT Bearer flows disabled.
   - **JWT**: the option to issue JWT-based access tokens for named users must be enabled. Without it the MCP endpoint answered `401 Invalid token` in our tests.
   - **Policies**: Permitted Users = "Admin approved users are pre-authorized", with permission set `Brightwater Home Services` selected.
   - **Start Page**: `None`. If you pick `OAuth` Setup demands an OAuth Start URL, which this app does not need.

4. Assign the permission set to every person who will connect:

   ```bash
   sf org assign permset --name BrightwaterHomeServices \
     --on-behalf-of <username> --target-org <alias>
   ```

   A user without the permission set cannot sign in, and a user with it but without the right data access gets "not found or no access" responses.

5. Copy the Consumer Key from Setup. You need it in the next step.

The MCP server URL has the form:

```
https://api.salesforce.com/platform/mcp/v1/d/<org-subdomain>/develop/custom/BrightwaterHomeServices
```

The `<org-subdomain>` is your org's My Domain prefix, for example `orgfarm-xxxxxxxxxx-dev-ed`. Take the exact value from the MCP server page in Setup.

## Connect a client

Each person signs in with their own Salesforce user. The first connection opens a browser for the login. The OAuth callback URL must match exactly what is registered in the External Client App.

### MCP Inspector (verified)

The app is registered with the callback `http://localhost:6274/oauth/callback`, which is the default port and path of MCP Inspector. In the server settings use:

| Field         | Value                                                              |
| ------------- | ------------------------------------------------------------------ |
| Transport     | Streamable HTTP                                                    |
| URL           | The MCP server URL above                                           |
| Client ID     | Consumer Key of `McpConnector` in this org                         |
| Client Secret | Empty                                                              |
| Redirect URI  | `http://localhost:6274/oauth/callback`                             |
| Scopes        | `mcp_api api refresh_token` (separated by spaces, not commas)      |

Enable "Request refresh token". To switch to another user, press Clear for the server, sign out of Salesforce in the browser (or use a private window), and connect again. Otherwise the browser reuses the existing Salesforce session and you are signed in as the same person.

### Other clients

- **`.mcp.json`** in this repository lists the servers without an `oauth` block. A client that handles OAuth on its own (for example by dynamic registration) may work without it, but the tools then run as whichever user that client signed in.
- To use `McpConnector` from a client, the client's callback URL has to be added to the External Client App first. For Claude Code an `oauth` block with `clientId` and `callbackPort` is supported, but the callback path it uses has not been checked against this app, so confirm it before relying on it.
- **Agentforce Vibes**: the `defaultuserorg` connection used the administrator's token in our tests, not the restricted user's. Re-authorizing it as another user was not verified.

### Persistent sign-in

The app is configured for long-lived sessions: the `RefreshToken` scope, refresh token rotation and a 30-day inactivity limit. Whether a given client reuses the stored refresh token instead of asking for a new login was **not verified** for every client. Check that a restart does not create a new row in `OauthToken` (see below).

## Verify who you are signed in as

Tool calls run as the user from the token, not as the user of your Salesforce CLI session. After connecting a client and calling any tool:

```bash
sf data query --target-org <alias> --query \
  "SELECT User.Username, AppName, CreatedDate, LastUsedDate, UseCount FROM OauthToken ORDER BY LastUsedDate DESC LIMIT 5"
```

- `AppName` should be `McpConnector` and `User.Username` the person you expect.
- After restarting the client and calling a tool again, `UseCount` of the same row should grow. A new row means the client asked for a new login.
- Another way: records created by `noteToCase` show the signing-in user as `CreatedBy`.

Do not test permissions as an administrator. An administrator sees all records and `USER_MODE` restricts nothing.

## Test permissions

The Case sharing default is `Private`, so visibility can be tested with ownership. Create Cases with a recognizable subject, one owned by a restricted user and one owned by an administrator:

```bash
sf data create record -o <alias> -s Case \
  -v "Subject='PERMTEST A visible to both' Status='New' Priority='Low' Origin='Web' OwnerId=<restricted user Id>"
sf data create record -o <alias> -s Case \
  -v "Subject='PERMTEST B admin only' Status='New' Priority='Low' Origin='Web' OwnerId=<admin user Id>"
```

Also create a `Working` Case and a `Closed` Case owned by the restricted user. Then connect as the restricted user:

| Call                                | Expected                                                          |
| ----------------------------------- | ----------------------------------------------------------------- |
| `caseInfo` on A                     | Case returned                                                     |
| `caseInfo` on B                     | "Case was not found or you haven't got access"                    |
| `noteToCase` on A                   | Comment created                                                   |
| `noteToCase` on B                   | Rejected, nothing written                                         |
| `CaseEscalation` on the Working one | Escalated, High priority, reason comment created                  |
| `CaseEscalation` on the Closed one  | "can't be escalated"                                              |
| `CaseEscalation` on B               | Rejected                                                          |

Contact and Account are public read/write in the `mcp` test org, so contact searches look the same for every user. Delete the test records afterwards.

## Run Apex tests

```bash
sf apex run test --target-org <alias> \
  --class-names CustomerSummaryTest CaseInfoTest NoteToCaseTest CaseEscalationTest \
  --result-format human --code-coverage --wait 10
```

Each test class covers one tool, including blank input, special characters, batches and the response limits.

## Troubleshooting

| Symptom                                                                                | Likely cause and fix                                                                                                                                                  |
| -------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Deploy: "Enter a valid parent external client app name"                                | The `McpConnector.eca-meta.xml` header is missing from the deploy. Deploy all External Client App files together.                                                      |
| Deploy: "couldn't update your OAuth link ... PACKAGED"                                 | `oauthLink` is present in `McpConnector_oauth.ecaOauth-meta.xml`. Remove it; it is org specific.                                                                      |
| Deploy: "Enter a valid contact email address"                                          | `contactEmail` is missing or invalid in `McpConnector.eca-meta.xml`.                                                                                                  |
| Sign-in works (token requests return 200) but the MCP URL returns `401` / "Invalid token" | JWT access tokens for named users are not enabled on the External Client App.                                                                                          |
| Inspector: "auth() returned AUTHORIZED without authorization code"                      | A follow-up to the 401 above, not a separate setting. Fix the 401, press Clear and reconnect.                                                                         |
| Sign-in is refused for a user                                                          | The user does not have the `BrightwaterHomeServices` permission set (admin-approved policy).                                                                           |
| Token is valid but the tools fail with API errors                                      | The user lacks `ApiEnabled`, or access to the Apex class or Flow.                                                                                                      |
| Redirect URI mismatch                                                                  | The client's callback URL differs from the one registered in the app. Register the exact URL (`http://localhost:<port>/<path>`), no wildcards.                         |
| Reconnecting still signs in as the previous user                                       | The browser keeps a Salesforce session. Sign out, or use a private window, and press Clear in the client.                                                              |
| Scope change has no effect                                                             | Tokens renewed with a refresh token keep their old scopes. Clear the client's saved state and sign in again.                                                           |

## Known limitations

Found while testing the tools against a live org:

- **Non-breaking space and zero-width characters inside a search term.** A term made only of such characters is treated as empty, but one inside or at the start of a name (`John Smith`) matches nothing, because `trim()` and the name comparison do not normalize it. The same applies to Case Ids that are padded with these characters.
- **`customerSummary` ordering.** Results are not sorted. When more than 20 contacts match, an exact match may fall outside the first 20.
- **`customerSummary` searches names only.** Account name, email, phone and Id are not searched. A contact with a salutation can be found by the SOQL `Name` but is then filtered out by the Apex comparison on first name plus last name.
- **`caseInfo` comments.** At most 10 newest comments are returned without a notice that the rest were dropped. Unpublished (internal) comments are returned too. Comments created in the same second have no stable order. `createdAt` is formatted in the user's time zone without a zone marker.
- **`noteToCase` and `CaseEscalation`** create internal comments only. The error text for a note over the length limit repeats the beginning of the note.
- **Calling an Apex method with `null`** from other Apex (not through MCP) throws a null pointer exception in some tools.
- **Tool metadata.** `noteToCase` is marked `destructive: true` although it only adds data, and the escalation tool name `CaseEscalationapex_CaseEscalation` looks generated. These are hints to the client and do not affect permissions.
- The user-mode checks have been exercised as an administrator. The restricted-user scenarios in [Test permissions](#test-permissions) still need to be run against the final permission set.

## Development

- Source format only, no managed package. Package directory: `force-app`.
- `.husky/pre-commit` runs `npm run precommit` (`lint-staged`: Prettier for Apex, XML, JSON, Markdown and others; ESLint for Aura and LWC). Run `npm install` once to enable it.
- Commit messages follow Conventional Commits with the scope of the area, for example `feat(metadata): ...`, `refactor(apex): ...`, `test(apex): ...`.
- When changing a tool's Apex class, also update the matching test class, the descriptions in `BrightwaterHomeServices.mcpServerDefinition-meta.xml`, and the permission set if new objects or fields are used.
- After changing OAuth metadata, run a `--dry-run` deploy against an org other than the one you retrieved from. This catches org specific values such as `consumerKey` and `oauthLink`.
