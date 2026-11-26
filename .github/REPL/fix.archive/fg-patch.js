// fg-patch.js -- add officeJsFailureGuidance flag to the compiled xlsx_js bundle (plan 162, H-MGF). Idempotent.
const fs = require('fs');
const D = process.argv[2] || '/app/api/node_modules/@officeagent-plugins/xlsx_js/dist/src';
function patch(f, reps) {
  const p = D + '/' + f; let s = fs.readFileSync(p, 'utf8');
  if (s.includes('officeJsFailureGuidance')) { console.log('skip', f); return; }
  if (!fs.existsSync(p + '.orig')) fs.writeFileSync(p + '.orig', s);
  for (const [re, to] of reps) {
    const n = (s.match(new RegExp(re.source, 'g')) || []).length;
    if (n !== 1) throw new Error(`${f}: ${re} matched ${n}`);
    s = s.replace(re, to);
  }
  fs.writeFileSync(p, s); console.log('patched', f);
}
patch('plugin.js', [
  [/(officeJsReliabilityGuidance: (\w+)\.ConfigEntry\.bool\(false\)\.flighted\('OfficeAgent\.XlsxJs\.OfficeJsReliabilityGuidance'\),)/,
   "$1\n    officeJsFailureGuidance: $2.ConfigEntry.bool(false).flighted('OfficeAgent.XlsxJs.OfficeJsFailureGuidance'),"],
  [/(\n(\s*)officeJsReliabilityGuidance: cfg\.officeJsReliabilityGuidance,)/, '$1\n$2officeJsFailureGuidance: cfg.officeJsFailureGuidance,'],
]);
patch('tools/excel-interact-document.js', [
  [/officeJsReliabilityGuidance = false\) \{/, 'officeJsReliabilityGuidance = false, officeJsFailureGuidance = false) {'],
  [/(\n(\s*)officeJsReliabilityGuidance: officeJsReliabilityGuidance && !readOnly,)/, '$1\n$2officeJsFailureGuidance: officeJsFailureGuidance && !readOnly,'],
  [/officeJsReliabilityGuidance = false, slowRoundTripThresholdMs/, 'officeJsReliabilityGuidance = false, officeJsFailureGuidance = false, slowRoundTripThresholdMs'],
  [/enableCustomConditionalFormatPrompt, officeJsReliabilityGuidance\);/, 'enableCustomConditionalFormatPrompt, officeJsReliabilityGuidance, officeJsFailureGuidance);'],
]);
patch('prompts/excel-interact-document/program-parameter-description.liquid', [
  [/(\{% if officeJsReliabilityGuidance %\}\{% include 'excel-interact-document\/_script-reliability' %\}\n\n\{% endif -%\}\n)/,
   "$1{% if officeJsFailureGuidance %}{% include 'excel-interact-document/_failure-guidance' %}\n\n{% endif -%}\n"],
]);
