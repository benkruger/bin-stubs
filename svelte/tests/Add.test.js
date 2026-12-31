import { render, screen } from "@testing-library/svelte";
import { expect, test } from "vitest";
import Add from "../src/Add.svelte";

test("Add", () => {
  render(Add, { a: 1, b: 2 });
  expect(screen.getByText("3")).toBeTruthy();
});
