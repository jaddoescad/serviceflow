import assert from "node:assert/strict";
import test from "node:test";
import { parseCliArgs, parseClockOutAt, selectActiveShift } from "./time-entry-cli.mjs";

test("parses the short clock-out command", () => {
  const args = parseCliArgs(["clock-out", "Alex Example", "6pm", "--yes"]);
  assert.equal(args.command, "clock-out");
  assert.equal(args.employee, "Alex Example");
  assert.equal(args.at, "6pm");
  assert.equal(args.yes, true);
});

test("converts Toronto local times to UTC", () => {
  const result = parseClockOutAt("6pm", {
    date: "2026-07-17",
    timeZone: "America/Toronto",
    now: new Date("2026-07-17T21:00:00.000Z"),
  });
  assert.equal(result.toISOString(), "2026-07-17T22:00:00.000Z");
});

test("accepts an explicit offset timestamp unchanged", () => {
  const result = parseClockOutAt("2026-07-17T18:00:00-04:00");
  assert.equal(result.toISOString(), "2026-07-17T22:00:00.000Z");
});

test("selects one active shift by a partial employee name", () => {
  const shift = selectActiveShift(
    [
      { user_name: "Alex Example", project_name: "Sample Renovation" },
      { user_name: "Jordan Sample", project_name: "Sample Renovation" },
    ],
    "alex",
  );
  assert.equal(shift.user_name, "Alex Example");
});

test("requires project disambiguation when names collide", () => {
  assert.throws(
    () =>
      selectActiveShift(
        [
          { user_name: "Alex Example", project_name: "Project One" },
          { user_name: "Alex Example", project_name: "Project Two" },
        ],
        "Alex Example",
      ),
    /Add --project/,
  );
});
