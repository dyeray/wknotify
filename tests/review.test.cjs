const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { resolve } = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

function fixture() {
    const counter = { innerText: "" };
    const input = { disabled: false };
    const clock = {
        dataset: { wrapUpCountClass: "count" },
        getElementsByClassName: name => name === "count" ? [counter] : [],
        querySelector: () => null,
        clicks: 0,
        click() {
            this.clicks++;
            counter.innerText = counter.innerText ? "" : "10";
        },
    };
    const location = new URL("https://www.wanikani.com/subjects/review");
    const document = {
        querySelector(selector) {
            if (selector === '[data-controller~="wrap-up"]') return clock;
            if (selector.startsWith("#user-response")) return input;
            return null;
        },
    };
    const script = readFileSync(resolve(__dirname, "../src/review.js"), "utf8");
    const run = vm.runInNewContext(script + "\nstartWrapUp", { location, document });
    return { run, counter, input, clock, location };
}

test("clicks the native clock once and leaves Wrap Up active on repeated checks", () => {
    const { run, clock } = fixture();
    assert.equal(run().state, "ready");
    assert.equal(run().done, "/dashboard");
    assert.equal(clock.clicks, 1);
});

test("preserves an active short session", () => {
    const { run, clock, counter } = fixture();
    counter.innerText = "3";
    assert.equal(run().state, "ready");
    assert.equal(clock.clicks, 0);
});

test("waits for the page to respond and never clicks outside reviews", () => {
    const { run, clock, input, location } = fixture();
    location.pathname = "/login";
    assert.equal(run().state, "wrong-page");
    location.pathname = "/subjects/review";
    input.disabled = true;
    assert.equal(run().state, "waiting");
    assert.equal(clock.clicks, 0);
    input.disabled = false;
    clock.click = () => {};
    assert.equal(run().state, "waiting");
    clock.getElementsByClassName = () => [];
    assert.equal(run().state, "failed");
});
