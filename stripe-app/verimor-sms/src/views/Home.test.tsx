import { render, getMockContextProps } from "@stripe/ui-extension-sdk/testing";
import { ContextView } from "@stripe/ui-extension-sdk/ui";

import Home from "./Home";

describe("Verimor dashboard view", () => {
  it("renders the integration panel", () => {
    const { wrapper } = render(<Home {...getMockContextProps()} />);

    expect(wrapper.find(ContextView)).toContainText("Verimor entegrasyonu");
    expect(wrapper.find(ContextView)).toContainText("Stripe hesabı");
    expect(wrapper.find(ContextView)).toContainText("Durum:");
  });
});
