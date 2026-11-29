import { createClient, type Client } from "@libsql/client/web";

export interface Env {
  TURSO_DATABASE_URL: string;
  TURSO_AUTH_TOKEN: string;
}

function getDb(env: Env): Client {
  return createClient({
    url: env.TURSO_DATABASE_URL,
    authToken: env.TURSO_AUTH_TOKEN,
  });
}

function json(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json",
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST, PUT, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, Authorization",
    },
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET, POST, PUT, OPTIONS",
          "Access-Control-Allow-Headers": "Content-Type, Authorization",
        },
      });
    }

    const url = new URL(request.url);
    const path = url.pathname;

    try {
      const db = getDb(env);

      // GET /health
      if (request.method === "GET" && path === "/health") {
        await db.execute("SELECT 1");
        return json({ ok: true, db: "connected" });
      }

      // GET /players/:id
      const playerGetMatch = path.match(/^\/players\/([^/]+)$/);
      if (request.method === "GET" && playerGetMatch) {
        const playerId = decodeURIComponent(playerGetMatch[1]);
        const res = await db.execute({
          sql: "SELECT id, display_name, cash, gems, state_json, last_sync_at FROM players WHERE id = ?",
          args: [playerId],
        });
        if (res.rows.length === 0) {
          return json({ error: "Player not found" }, 404);
        }
        return json({ player: res.rows[0] });
      }

      // PUT /players/:id/state
      const playerPutMatch = path.match(/^\/players\/([^/]+)\/state$/);
      if (request.method === "PUT" && playerPutMatch) {
        const playerId = decodeURIComponent(playerPutMatch[1]);
        const body = (await request.json()) as {
          display_name?: string;
          cash?: number;
          gems?: number;
          state_json?: unknown;
        };

        const stateStr =
          typeof body.state_json === "string"
            ? body.state_json
            : JSON.stringify(body.state_json ?? {});

        await db.execute({
          sql: `INSERT INTO players (id, display_name, cash, gems, state_json, last_sync_at)
                VALUES (?, ?, ?, ?, ?, unixepoch())
                ON CONFLICT(id) DO UPDATE SET
                  display_name = COALESCE(excluded.display_name, players.display_name),
                  cash = COALESCE(excluded.cash, players.cash),
                  gems = COALESCE(excluded.gems, players.gems),
                  state_json = excluded.state_json,
                  last_sync_at = unixepoch()`,
          args: [
            playerId,
            body.display_name ?? "Player",
            body.cash ?? 1500,
            body.gems ?? 0,
            stateStr,
          ],
        });

        return json({ ok: true, player_id: playerId });
      }

      // GET /ventures/:id (visit another player's business venture)
      const ventureGetMatch = path.match(/^\/ventures\/([^/]+)$/);
      if (request.method === "GET" && ventureGetMatch) {
        const ventureId = decodeURIComponent(ventureGetMatch[1]);
        const res = await db.execute({
          sql: `SELECT v.id, v.owner_id, p.display_name AS owner_name, v.name, v.level, v.layout_json, v.updated_at
                FROM ventures v
                JOIN players p ON p.id = v.owner_id
                WHERE v.id = ?`,
          args: [ventureId],
        });
        if (res.rows.length === 0) {
          return json({ error: "Venture not found" }, 404);
        }
        return json({ venture: res.rows[0] });
      }

      // POST /ventures/:id/interact (record a visitor interaction)
      const interactMatch = path.match(/^\/ventures\/([^/]+)\/interact$/);
      if (request.method === "POST" && interactMatch) {
        const ventureId = decodeURIComponent(interactMatch[1]);
        const body = (await request.json()) as {
          visitor_id?: string;
          action_type?: string;
          payload?: unknown;
        };

        if (!body.visitor_id || !body.action_type) {
          return json({ error: "visitor_id and action_type are required" }, 400);
        }

        const visitId = crypto.randomUUID();
        const payloadStr = JSON.stringify(body.payload ?? {});

        await db.execute({
          sql: `INSERT INTO visits (id, visitor_id, venture_id, action_type, payload_json)
                VALUES (?, ?, ?, ?, ?)`,
          args: [visitId, body.visitor_id, ventureId, body.action_type, payloadStr],
        });

        return json({ ok: true, visit_id: visitId }, 201);
      }

      // POST /iap/verify (placeholder for Google Play / Apple StoreKit verification)
      if (request.method === "POST" && path === "/iap/verify") {
        return json(
          { error: "Not implemented: wire Google Play / Apple StoreKit receipt verification here." },
          501
        );
      }

      return json({ error: "Not found" }, 404);
    } catch (err) {
      const message = err instanceof Error ? err.message : "Internal error";
      return json({ error: message }, 500);
    }
  },
};
