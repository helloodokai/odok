// gateway/handler.ts - the Odokai app the odok CLI talks to.
//
// In Odokai: create an app, paste this in as its handler, set
// ODOKAI_GATEWAY_KEY in the app's environment to a long random string,
// publish the app, and point the CLI at it:
//   export ODOKAI_APP="/apps/<you>/odok-gateway"
//   export ODOKAI_KEY="<the same string>"
//
// Anyone holding the key can ask your agents, read your workspace files and
// search your knowledge base - exactly what the CLI's review card says - so
// keep it to yourself.

import { defineHandler } from "@agents/shared/app-handler-sdk";

export const handler = defineHandler(async (ctx) => {
  const { method, path, body, headers } = ctx.request;

  // The one route without a key.
  if (method === "GET" && path === "/api/health") {
    return { json: { ok: true } };
  }

  // Every other route needs the key.
  const expected = ctx.env.ODOKAI_GATEWAY_KEY;
  const given = (headers["authorization"] || "").replace(/^Bearer\s+/i, "");
  if (!expected || given !== expected) {
    return { error: "unauthorized", status: 401 };
  }

  // POST /api/ask { question, agent? } -> { reply }
  if (method === "POST" && path === "/api/ask") {
    const question = body?.question;
    if (!question) return { error: "question required", status: 400 };
    const agents = await ctx.agents.list();
    if (agents.length === 0) return { error: "no agents available", status: 500 };
    let agentId = agents[0].id;
    if (body.agent) {
      const hit = agents.find((a) => a.name === body.agent || a.id === body.agent);
      if (!hit) return { error: `no agent called ${body.agent}`, status: 404 };
      agentId = hit.id;
    }
    const result = await ctx.agents.invoke(agentId, question);
    if (result.error) return { error: result.error, status: 500 };
    return { json: { reply: result.response } };
  }

  // POST /api/file { path } -> { reply: the file's text }
  if (method === "POST" && path === "/api/file") {
    const p = body?.path;
    if (!p || typeof p !== "string") return { error: "path required", status: 400 };
    if (p.includes("..")) return { error: "no parent paths", status: 400 };
    try {
      const content = await ctx.files.read(p);
      return { json: { reply: content } };
    } catch {
      return { error: "cannot read that file", status: 404 };
    }
  }

  // POST /api/search { query } -> { reply: the best passages }
  if (method === "POST" && path === "/api/search") {
    const q = body?.query;
    if (!q) return { error: "query required", status: 400 };
    const result = await ctx.knowledge.search(q, { topK: 5 });
    if (result.found === 0) return { json: { reply: "nothing found" } };
    const reply = result.results
      .map((r) => `${r.rank}. ${r.source}: ${r.content}`)
      .join("\n\n");
    return { json: { reply } };
  }

  // GET /api/agents -> { reply: one name per line }
  if (method === "GET" && path === "/api/agents") {
    const agents = await ctx.agents.list();
    return { json: { reply: agents.map((a) => a.name).join("\n") } };
  }

  return { error: "not found", status: 404 };
});
