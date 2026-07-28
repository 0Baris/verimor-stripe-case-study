import { render, getMockContextProps } from "@stripe/ui-extension-sdk/testing";
import { ContextView } from "@stripe/ui-extension-sdk/ui";

import Customers from "./Customers";

describe("CustomersView", () => {
  it("renders the Verimor customer view", () => {
    const { wrapper } = render(<Customers {...getMockContextProps()} />);
    expect(wrapper.find(ContextView)).toContainText("Verimor müşteri görünümü hazır.");
  });
});
