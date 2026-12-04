# Stage 2: The Admin Console and the core building blocks

## What you will learn
By the end of this stage you will have built a realm called `shop` by hand in the Admin Console, and you will understand what each piece is for:

- **Realm**: an isolated space for one project
- **Users** and the **User Profile** (custom attributes)
- **Realm roles** vs **client roles**, and **composite roles**
- **Groups** and **sub-groups**, and how roles are inherited
- **Clients**: public vs confidential, and which flows they allow
- **Client scopes** and **protocol mappers**: what goes inside a token
- How to **check your work** by looking inside a real token

You need Keycloak from stage 1 running (`cd ../01-keycloak-postgres && docker compose up -d`).

## The big picture

```
Keycloak
└── Realm "shop"                         one project = one realm
    ├── Realm roles: customer, admin     roles that mean something everywhere in the project
    ├── Clients                          the applications that use Keycloak
    │   ├── shop-api                     a backend API (receives tokens)
    │   │   └── Client roles: orders-read, orders-write, manager
    │   └── test-cli                     a client we use to get tokens with curl
    ├── Groups
    │   └── support-team  ──► orders-read
    │       └── leads     ──► orders-write   (+ inherits orders-read)
    ├── Client scopes                    reusable bundles of claims (profile, email, phone, loyalty...)
    └── Users: hassan, sara, lina, boss
```

## New concepts

### 1. Realm
A realm is a completely isolated space: its own users, roles, clients, login page, password rules, and token settings. Realms cannot see each other. A user in realm `shop` cannot log in to realm `school`.

Rules of thumb:
- **Never put your app's users in `master`.** `master` is only for administering Keycloak.
- **One realm per project** (or per customer, if each customer needs fully separate users and settings).
- Several apps that should share one login (SSO) go into the **same** realm, as separate clients.

Every realm gets its own URLs. The important one is the **issuer**: `http://localhost:8080/realms/shop`. Your apps use it to find everything else.

### 2. Users and the User Profile
A user has a username, email, first and last name, credentials (password, OTP...), and **attributes** (extra key/value data such as a phone number).

Since Keycloak 24, attributes must be declared first in **Realm settings → User profile**. An attribute that is not declared cannot be edited in the console, and is silently dropped in some cases. Declaring it also lets you set:
- **Who can see and edit it** (only admins, or the user too on their account page)
- **Validations** (max length, allowed values, regex...)

In this stage we add two:
- `phoneNumber`: Keycloak already knows this one. Its built-in `phone` scope reads it.
- `loyaltyLevel`: our own, with allowed values `bronze`, `silver`, `gold`, editable only by admins.

### 3. Roles: realm roles vs client roles
A **role** is a name for a permission. Keycloak does not know what `orders-write` *means*. It only puts the name in the token, and **your application decides** what is allowed.

| | Realm role | Client role |
| --- | --- | --- |
| Belongs to | the whole realm | one client (app) |
| Use it for | broad, project-wide roles | permissions of one specific app |
| Example | `customer`, `admin` | `orders-read` on `shop-api` |
| Where it appears in the token | `realm_access.roles` | `resource_access.<client>.roles` |

Why client roles? Imagine `shop-api` and `blog-api` both have an `editor` role. As client roles they live in different boxes (`resource_access.shop-api` vs `resource_access.blog-api`) and never clash.

> Tip: avoid `:` in role names (use `orders-read`, not `orders:read`). Some libraries, like the Node.js adapter we meet in stage 6, split role names on `:`.

### 4. Composite roles
A composite role contains other roles. Give someone `manager` and they automatically get `orders-read` and `orders-write`. The token shows **all** of them (`manager`, `orders-read`, `orders-write`), so your app only needs to check the specific permission.

### 5. Groups and sub-groups
A group is a set of users that share roles (and attributes). Instead of assigning 5 roles to each new support agent, you add them to `support-team`.

- Roles assigned to a group are **inherited** by its members.
- A **sub-group** inherits the roles of its parent. A member of `support-team/leads` gets `orders-write` (from `leads`) **and** `orders-read` (from `support-team`).
- Groups can be put in the token with the **Group Membership** mapper (claim `groups`).

Roles vs groups: a role says *what you can do*, a group says *who you are with*. In practice you assign roles **to groups**, and put users **in groups**.

### 6. Clients
A client is an application that uses Keycloak. Two questions define a client:

**Can it keep a secret?** (the *Client authentication* switch)
| Type | Client authentication | Examples |
| --- | --- | --- |
| **Confidential** | ON: has a `client_secret` | backend web app, API, server-to-server job |
| **Public** | OFF: no secret | React/Angular SPA, mobile app, CLI. Anyone can read their code, so a secret would not stay secret |

**Which flows may it use?** (the *Authentication flow* checkboxes)
| Checkbox | Flow | Used in |
| --- | --- | --- |
| Standard flow | Authorization Code (+ PKCE): user logs in on the Keycloak page | stage 5 |
| Direct access grants | Password grant: the app sends username + password | testing only (our `test-cli`) |
| Service accounts roles | Client Credentials: the app logs in as itself, no user | stage 3 |

A pure API (like `shop-api`) usually has **no flow enabled**: it never logs anyone in, it only checks tokens that other clients obtained. We still create it as a client so it can own client roles.

### 7. Client scopes and protocol mappers
A **protocol mapper** is a rule that puts one piece of data into the token. For example, "copy user attribute `loyaltyLevel` into a claim called `loyalty_level`".

A **client scope** is a reusable, named bundle of mappers. Keycloak comes with several: `profile` (name, username), `email`, `roles` (realm_access / resource_access), `phone`, `address`...

Each client chooses its scopes as:
- **Default**: always added to the token.
- **Optional**: added only when the app asks for it, e.g. `scope=openid phone loyalty`.

Mappers can also be attached directly to one client (tab *Client scopes → test-cli-dedicated*). We do that for two mappers on `test-cli`:
- **Audience** mapper: adds `shop-api` to the `aud` claim. `aud` says *who the token is for*. In stage 4 our API will reject tokens that are not meant for it.
- **Group Membership** mapper: adds the `groups` claim.

### 8. Check your work: look inside the token
Everything above ends up in the **access token** (a JWT). The quickest way to know your setup works is to log in and read the token:

```bash
./scripts/get-token.sh sara sara
```
You can also paste a token into https://jwt.io to see it decoded.

## Build it yourself in the Admin Console

Open http://localhost:8080/admin and log in with `admin` / `admin`.

### Step 1: Create the realm
1. Top-left realm dropdown → **Create realm**.
2. Realm name: `shop` → **Create**.
3. **Realm settings → General**: Display name `Shop`. **Login** tab: turn on *Login with email*.

### Step 2: Declare the custom attributes
1. **Realm settings → User profile → Create attribute**.
2. `phoneNumber`, display name `Phone number`. Who can edit: Admin and User. Who can view: Admin and User. Save.
3. `loyaltyLevel`, display name `Loyalty level`. Who can edit: Admin only. Validator: **options** with `bronze`, `silver`, `gold`. Save.

### Step 3: Realm roles
**Realm roles → Create role**: `customer`, then `admin`.

### Step 4: The `shop-api` client and its roles
1. **Clients → Create client**. Client ID: `shop-api` → Next.
2. Client authentication: **ON**. Uncheck *Standard flow* and *Direct access grants* (no flow at all) → Next → Save.
3. **Roles** tab → Create role: `orders-read`, then `orders-write`, then `manager`.
4. Open `manager` → **Action → Add associated roles** → *Filter by clients* → select `orders-read` and `orders-write`. `manager` is now a composite role.

### Step 5: The `test-cli` client
1. **Clients → Create client**. Client ID: `test-cli` → Next.
2. Client authentication: **OFF** (public). Uncheck *Standard flow*, check **Direct access grants** → Next → Save.
3. **Client scopes** tab → click `test-cli-dedicated` → **Configure a new mapper**:
   - **Audience**: name `audience shop-api`, Included Client Audience `shop-api`, Add to access token ON. Save.
   - **Group Membership**: name `groups`, Token Claim Name `groups`, Full group path ON. Save.

### Step 6: Groups
1. **Groups → Create group**: `support-team`.
2. Open it → **Role mapping → Assign role** → *Filter by clients* → `shop-api` `orders-read`.
3. **Attributes** tab: `department` = `support`.
4. Back in `support-team` → **Child groups → Create group**: `leads`. Give `leads` the client role `orders-write`.

### Step 7: Users
The password is **not** on the "Create user" form. You create the user first, then set the password in the **Credentials** tab.

#### 7a. hassan (full walkthrough)
1. **Users → Add user** (or **Create new user**).
2. Fill in the form:
   - Email verified: **ON** (otherwise Keycloak asks the user to verify their email on first login)
   - Username `hassan`, Email `hassan@example.com`, First name `Hassan`, Last name `Customer`
   - Phone number `+970599000000`, Loyalty level `gold` (these fields exist because of step 2)
3. Click **Create**. The user's page opens with tabs at the top.
4. **Credentials** tab → **Set password**:
   - Password and confirmation: `hassan`
   - **Temporary: OFF**. If it stays ON, the user must change the password on first login, and `get-token.sh` fails with "Account is not fully set up".
   - **Save** → confirm **Save password**.
5. **Role mapping** tab → **Assign role** → in the top-left dropdown pick **Filter by realm roles** → tick `customer` → **Assign**.
6. Check it: `./scripts/get-token.sh hassan hassan "phone loyalty"`

#### 7b. The other users
Same steps 1 to 5, with these differences:

| Username | Email | Password | Role mapping | Groups (button **Join Groups** on the create form, or the **Groups** tab later) |
| --- | --- | --- | --- | --- |
| `sara` | sara@example.com | `sara` | realm role `customer` | `support-team` |
| `lina` | lina@example.com | `lina` | realm role `customer` | click the arrow on `support-team`, then tick `leads` |
| `boss` | boss@example.com | `boss` | realm role `admin`, then **Assign role** again → **Filter by clients** → search `manager` → `shop-api manager` | (none) |

Leave phone number and loyalty level empty for these three.

### Step 8: Your own client scope
1. **Client scopes → Create client scope**: name `loyalty`, type **None**, Include in token scope ON → Save.
2. **Mappers → Configure a new mapper → User Attribute**: name `loyalty level`, User Attribute `loyaltyLevel`, Token Claim Name `loyalty_level`, Claim JSON type `String`, Add to access token ON. Save.
3. **Clients → test-cli → Client scopes → Add client scope** → `loyalty` → **Add → Optional**.

### Step 9: Check it
```bash
chmod +x scripts/*.sh
./scripts/get-token.sh hassan hassan "phone loyalty"
./scripts/get-token.sh sara sara
./scripts/get-token.sh lina lina
./scripts/get-token.sh boss boss
```

Expected result (tested on Keycloak 26.8.2):

| User | `realm_access.roles` | `resource_access.shop-api.roles` | `groups` | Extra |
| --- | --- | --- | --- | --- |
| hassan | `customer` | (none) | (none) | `phone_number`, `loyalty_level: gold` (only with `"phone loyalty"`) |
| sara | `customer` | `orders-read` | `/support-team` | |
| lina | `customer` | `orders-write`, `orders-read` | `/support-team/leads` | `orders-read` comes from the parent group |
| boss | `admin` | `manager`, `orders-write`, `orders-read` | (none) | the composite expands |

Every token has `"aud": "shop-api"` (the audience mapper) and `"azp": "test-cli"` (the client that asked).

## Stuck or want to skip ahead?
`scripts/import-solution.sh` builds the exact same realm through the **Admin REST API**:

```bash
./scripts/import-solution.sh --reset   # deletes "shop" and recreates it
```

Read the script: each step is the API call behind one of the console steps above. Everything you click in the console is an HTTP request to this API. Open your browser's DevTools → Network tab while using the console to see them.

## Files

| File | Contents |
| --- | --- |
| `README.md` | This guide |
| `scripts/get-token.sh` | Log in as a user and print the important claims of the access token |
| `scripts/import-solution.sh` | Build the reference realm with the Admin REST API |
| `scripts/lib.sh` | Shared helpers (admin token, JWT decoding) |
| `solution/shop-realm.json` | Roles, groups, users and clients of the reference realm |

## Things I found while testing
- Keycloak already has a client scope named **`phone`**. It reads the attribute `phoneNumber` and writes the standard OIDC claim `phone_number`. My first attempt created my own `phone` scope and failed with "already exists". That is why this stage uses the built-in `phone` scope plus our own `loyalty` scope.
- Built-in optional scopes on every new client: `address`, `phone`, `offline_access`, `organization`, `microprofile-jwt`. Default ones: `web-origins`, `acr`, `roles`, `profile`, `basic`, `email`.

## Exercises
1. **Inheritance:** move `sara` from `support-team` to `support-team/leads`. Get a new token. What changed? Does the **old** token change too? Why not?
2. **Composite:** remove `orders-write` from the `manager` composite. Check boss's token.
3. **Default vs optional:** change `loyalty` on `test-cli` from Optional to Default. Now run `./scripts/get-token.sh hassan` without extra scopes. What appears?
4. **User Profile:** try to set hassan's loyalty level to `platinum`. What happens? Then log in as hassan on http://localhost:8080/realms/shop/account. Can he edit his phone number? His loyalty level?
5. **Token lifespan:** in **Realm settings → Tokens**, set Access Token Lifespan to 1 minute. Get a token and check `exp - iat` in the decoded payload.
6. **Realm isolation:** create a second realm `school` with a user `hassan`. Try `REALM=school ./scripts/get-token.sh hassan hassan`. Why does it fail? (Hint: which clients exist in `school`?)
7. **Export:** run `../01-keycloak-postgres/scripts/export-realm.sh shop` and compare the export with `solution/shop-realm.json`. What extra things did Keycloak add?

## Next
In stage 3 we stay with curl and go deeper into tokens: the different grant types (client credentials, refresh), how APIs validate tokens online (introspection) and offline (JWKS), what logout really does, and the Admin REST API.
