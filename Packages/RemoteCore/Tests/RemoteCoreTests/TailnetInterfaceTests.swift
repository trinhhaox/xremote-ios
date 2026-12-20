import Testing
@testable import RemoteCore

@Suite struct TailnetInterfaceTests {
    @Test(arguments: [("utun4", "100.64.0.1"), ("utun0", "100.127.255.254"), ("utun4", "fd7a:115c:a1e0::1")])
    func recognisesTailscale(interface: String, address: String) {
        #expect(TailnetInterface.isTailnet(interface: interface, address: address))
    }

    @Test(arguments: [
        ("pdp_ip0", "100.70.1.2"), ("utun3", "10.8.0.2"), ("utun3", "100.63.0.1"), ("utun3", "100.128.0.1"),
        ("utun1", "fe80::1%utun1"), ("en0", "192.168.1.5"), ("utun2", "")
    ])
    func ignoresOtherNetworks(interface: String, address: String) {
        #expect(!TailnetInterface.isTailnet(interface: interface, address: address))
    }
}
