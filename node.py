from gpu_nic_pairing import GPU, NIC

class Node:
    def __init__(self, hostname):
        self.hostname = hostname
        self.oam_nic_pairings = {}

    def add_gpu_nic_pairing(self, gpu, nic):
        self.oam_nic_pairings[gpu] = nic

    def to_dict(self):
        return {
            "hostname": self.hostname,
            "pairings": [
                {"gpu": gpu.to_dict(), "nic": nic.to_dict()}
                for gpu, nic in self.oam_nic_pairings.items()
            ]
        }


    @staticmethod
    def from_dict(data):
        node = Node(data["hostname"])
        for pair in data["pairings"]:
            gpu = GPU.from_dict(pair["gpu"])
            nic = NIC.from_dict(pair["nic"])
            node.add_gpu_nic_pairing(gpu, nic)
        return node
