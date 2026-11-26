// 163 C: register the extracted OfficeAgent Excel system prompt (ojs.system.md,
// inlined by gen_patch.py into dsh-ojs.patch.yml as config.text) as the single
// complete, literal dsh system-prompt section. config.flights is a label only
// (flights already rendered into the text, e.g. MinimizeToolCalls).
const name = "ojs-prompt";
const inject = ["systemPrompt"];
function apply(ctx, config) {
	const text = config?.text;
	if (typeof text !== "string" || text.length === 0) throw new Error("ojs-prompt: config.text is required");
	ctx.systemPrompt.section({ name: "ojs:system", order: 0, text, complete: true, interpolate: false });
}
export { apply, inject, name };
