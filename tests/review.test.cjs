const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { resolve } = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

function fixture(overrides = {}, path = "/subjects/review") {
    const subjects = [1, 2, 3, 4].map(id => ({ id }));
    const queue = {
        activeQueue: subjects.slice(0, 2),
        backlogQueue: subjects.slice(2),
        remainingIds: [5, 6, 7],
        totalItems: 7,
        questionOrder: "readingFirst",
        updateQuizProgress() { this.updated = true; },
        nextItem() { this.next = true; },
        ...overrides,
    };
    const quiz = { input: true };
    const element = { dataset: { quizQueueDoneUrlValue: "/dashboard" } };
    const document = {
        querySelector(selector) {
            if (selector === "#quiz-queue") return element;
            if (selector === "#user-response") return quiz;
            return null;
        },
    };
    const context = vm.createContext({
        document,
        location: { origin: "https://www.wanikani.com", pathname: path },
        Stimulus: { getControllerForElementAndIdentifier: () => ({ quizQueue: queue }) },
    });
    context.window = context;
    vm.runInContext("Math.random = () => 0", context);
    const adapter = readFileSync(resolve(__dirname, "../src/review.js"), "utf8");
    return { queue, context, run: cap => vm.runInContext(adapter + "\ncapReview(" + cap + ")", context) };
}

test("caps the native review queue without changing grading settings", () => {
    const { queue, run } = fixture();
    assert.equal(run(5).state, "ready");
    assert.deepEqual(Array.from(queue.activeQueue, subject => subject.id), [1, 2]);
    assert.deepEqual(Array.from(queue.backlogQueue, subject => subject.id), [3, 4]);
    assert.deepEqual(Array.from(queue.remainingIds), [5]);
    assert.equal(queue.totalItems, 5);
    assert.equal(queue.questionOrder, "readingFirst");
    assert.equal(queue.updated, true);
    assert.equal(queue.next, true);
});

test("supports a cap below the active queue size", () => {
    const { queue, run } = fixture();
    const result = run(1);
    assert.equal(result.count, 1);
    assert.equal(result.done, "/dashboard");
    assert.deepEqual(Array.from(queue.activeQueue, subject => subject.id), [1]);
    assert.equal(queue.backlogQueue.length, 0);
    assert.equal(queue.remainingIds.length, 0);
});

test("leaves a smaller queue untouched", () => {
    const { queue, run } = fixture();
    assert.equal(run(10).count, 7);
    assert.equal(queue.updated, undefined);
});

test("keeps a zero, unrecognized or off-route queue out of review mode", () => {
    assert.equal(fixture({ totalItems: 0 }).run(10).state, "waiting");
    assert.equal(fixture({ nextItem: undefined }).run(10).state, "waiting");
    assert.equal(fixture({}, "/login").run(10).state, "wrong-page");
});

test("samples across loaded subjects and deferred IDs without duplicates", () => {
    const { queue, context, run } = fixture();
    vm.runInContext("Math.random = () => 0.999", context);
    assert.equal(run(5).count, 5);
    assert.deepEqual(Array.from(queue.activeQueue, s => s.id), [1, 2]);
    assert.deepEqual(Array.from(queue.backlogQueue, s => s.id), [3, 4]);
    assert.deepEqual(Array.from(queue.remainingIds), [7]);
});

test("an all-ID draw still starts with a random loaded subject", () => {
    const { queue, context, run } = fixture();
    vm.runInContext("Math.random = () => 0.7", context);
    assert.equal(run(2).count, 2);
    assert.deepEqual(Array.from(queue.activeQueue, s => s.id), [3]);
    assert.deepEqual(Array.from(queue.remainingIds), [5]);
});

test("retry is opt-in, reversible and does not stack", () => {
    const { context, run } = fixture();
    const fail = { action: "fail", message: null };
    const checker = { evaluate() { assert.equal(this, checker); return fail; } };
    const original = checker.evaluate;
    context.Stimulus.controllers = [{ answerChecker: checker }];
    run(10);
    assert.equal(checker.evaluate, original);
    context.capReview(10, true);
    context.setReviewRetry(true);
    const question = { item: { id: 1 }, questionType: "meaning", response: "typo" };
    assert.equal(checker.evaluate(question).action, "retry");
    assert.equal(checker.evaluate({ ...question, response: "other" }).action, "retry");
    assert.equal(checker.evaluate(question).action, "retry");
    assert.equal(checker.evaluate(question), fail);
    context.setReviewRetry(false);
    assert.equal(checker.evaluate, original);
});

test("retry preserves native results and falls back on unknown site versions", () => {
    const { context, run } = fixture();
    run(10);
    assert.equal(context.capReview(10, true).state, "ready");
    const checker = { evaluate: q => q.result };
    context.Stimulus.controllers = [{ answerChecker: checker }];
    context.setReviewRetry(true);
    const question = { item: { id: 1 }, questionType: "reading", response: "a" };
    for (const action of ["pass", "retry", "unknown"]) {
        const result = { action };
        assert.equal(checker.evaluate({ ...question, result }), result);
    }
    const result = { action: "fail" };
    assert.equal(checker.evaluate({ result }), result);
    for (const id of [1, 2])
        assert.equal(checker.evaluate({ ...question, item: { id }, result }).action, "retry");
});
