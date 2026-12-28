import assert from "node:assert/strict";
import { buildCsv } from "../src/lib/csv";

const output = buildCsv(
  ["Hospital", "Notes", "Amount"],
  [
    ['St. Mary, Madurai', 'Said "urgent"', 1250],
    ["=1+1", "+HYPERLINK(\"https://example.invalid\")", -25],
    ["   @SUM(A1:A2)", "\t=CMD()", "-12.50"],
    ["Normal", "Line one\r\nLine two", 0],
    ["\uFEFF=WEBSERVICE()", "safe", 1],
  ],
);

assert.ok(output.startsWith("\uFEFF"), "CSV should include a UTF-8 BOM");
assert.ok(output.includes('"St. Mary, Madurai"'), "commas should remain inside quoted cells");
assert.ok(output.includes('"Said ""urgent"""'), "embedded quotes should be doubled");
assert.ok(output.includes('"\'=1+1"'), "equals-prefixed text should be neutralized");
assert.ok(output.includes('"\'+HYPERLINK('), "plus-prefixed text should be neutralized");
assert.ok(output.includes('"\'   @SUM('), "formula after leading whitespace should be neutralized");
assert.ok(output.includes('"\'\t=CMD()"' ), "tab-prefixed formula text should be neutralized");
assert.ok(output.includes('"\'\uFEFF=WEBSERVICE()"' ), "BOM-prefixed formula text should be neutralized");
assert.ok(output.includes('"-25"'), "numeric negative values should remain numeric");
assert.ok(output.includes('"\'-12.50"'), "string-form negative values should be treated as text");
assert.ok(output.includes('"Line one Line two"'), "line breaks should not create extra records");

console.log("CSV export regression checks passed.");
