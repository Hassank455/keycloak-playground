// The claims we use from a Keycloak access token (see stage 3 for all of them).
import type { JWTPayload } from 'jose';

export interface KeycloakToken extends JWTPayload {
  sub: string;
  typ?: string; // "Bearer" for access tokens, "ID" / "Refresh" for the others
  azp?: string; // the client that asked for the token
  preferred_username?: string;
  email?: string;
  groups?: string[];
  realm_access?: { roles: string[] };
  resource_access?: Record<string, { roles: string[] }>;
}
