import {
	badRequest,
	defineHandler,
	errorResult,
	json,
	notFound,
	unauthorized,
} from "@odokai/shared/app-runtime";

// The agents this gateway may put a question to. The same ids as
// contract.json uses.agents — the contract is the allowlist; this keeps the
// error messages friendly and /api/agents honest about what works.
// Replace these with the ids of the agents you want to allow (each agent's
// id is in its settings in Odokai).
const ALLOWED_AGENTS = [
	"your-default-agent-id", // the one `odok ask` uses when ODOKAI_AGENT is unset
	"another-agent-id",
];
const DEFAULT_AGENT = ALLOWED_AGENTS[0];

/** The bearer token from the Authorization header, or null. */
function bearer(ctx: { request: { headers: Record<string, string> } }): string | null {
	const auth = ctx.request.headers["authorization"] ?? "";
	return auth.startsWith("Bearer ") ? auth.slice("Bearer ".length) : null;
}

/** null when the caller may pass, or the error result to return. */
function checkKey(ctx: { request: { headers: Record<string, string> }; env: Record<string, string> }) {
	const expected = ctx.env?.ODOKAI_GATEWAY_KEY;
	if (!expected)
		return errorResult(
			"the gateway key is not set — answer ODOKAI_GATEWAY_KEY in Studio › Environment",
			503,
		);
	if (bearer(ctx) !== expected) return unauthorized("bad or missing gateway key");
	return null;
}

export const { handler } = defineHandler({
	"GET /api/health": async () =>
		json({ ok: true, service: "odok-gateway", agents: ALLOWED_AGENTS.length }),

	"POST /api/ask": async (
		ctx,
		{ body }: { body: { question?: string; agent?: string } },
	) => {
		const denied = checkKey(ctx);
		if (denied) return denied;
		if (!body.question || !body.question.trim())
			return badRequest("question is required");
		const wanted = (body.agent ?? "").trim();
		const known = await ctx.agents.list();
		const agent = wanted
			? (known.find((a) => a.id === wanted || a.name === wanted)?.id ?? null)
			: DEFAULT_AGENT;
		if (!agent || !ALLOWED_AGENTS.includes(agent))
			return badRequest(
				`unknown agent — run \`odok agents\` for the ones this gateway allows`,
			);
		const result = await ctx.agents.invoke(agent, body.question);
		if (result.error) return errorResult(result.error, 502);
		return json({ reply: result.response });
	},

	"POST /api/file": async (ctx, { body }: { body: { path?: string } }) => {
		const denied = checkKey(ctx);
		if (denied) return denied;
		if (!body.path) return badRequest("path is required");
		if (body.path.startsWith("/") || body.path.includes(".."))
			return badRequest("path must be workspace-relative, like reports/q4.md");
		if (!(await ctx.files.exists(body.path))) return notFound("no such file");
		const content = await ctx.files.read(body.path, { noCache: true });
		return json({ path: body.path, content });
	},

	"POST /api/search": async (ctx, { body }: { body: { query?: string } }) => {
		const denied = checkKey(ctx);
		if (denied) return denied;
		if (!body.query || !body.query.trim()) return badRequest("query is required");
		const { found, results } = await ctx.knowledge.search(body.query, { topK: 5 });
		return json({
			found,
			results: results.map((r) => ({
				rank: r.rank,
				content: r.content,
				source: r.source ?? r.workspacePath ?? null,
			})),
		});
	},

	"GET /api/agents": async (ctx) => {
		const denied = checkKey(ctx);
		if (denied) return denied;
		const agents = await ctx.agents.list();
		return json({
			agents: agents
				.filter((a) => ALLOWED_AGENTS.includes(a.id))
				.map((a) => ({ id: a.id, name: a.name })),
			default: DEFAULT_AGENT,
		});
	},
});
