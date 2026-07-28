import { render, getMockContextProps } from "@stripe/ui-extension-sdk/testing";
import { ContextView } from "@stripe/ui-extension-sdk/ui";

import CustomerDetails from "./CustomerDetails";

describe("CustomerDetailsView", () => {
  it("renders the Verimor customer details view", () => {
    const { wrapper } = render(<CustomerDetails {...getMockContextProps()} />);
    expect(wrapper.find(ContextView)).toContainText("Verimor müşteri detayları görünümü hazır.");
  });
});
