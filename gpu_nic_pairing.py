class GPU:
    def __init__(self, hip_id, oam_id, bdf):
        self.hip_id = hip_id
        self.oam_id = oam_id
        self.bdf = bdf

    def to_dict(self):
        return {
            "hip_id": self.hip_id,
            "oam_id": self.oam_id,
            "bdf": self.bdf
        }
    
    @staticmethod
    def from_dict(data):
        return GPU(data["hip_id"], data["oam_id"], data["bdf"])
    
    def __repr__(self):
        return f"Hip-ID: {self.hip_id} --- OAM-ID: {self.oam_id} --- BDF: {self.bdf}"

    def __str__(self):
        return self.__repr__()



class NIC:
    def __init__(self, netdev, linkname, bdf, ip):
        self.netdev = netdev
        self.linkname = linkname
        self.bdf = bdf
        self.ip = ip

    def to_dict(self):
        return {
            "netdev": self.netdev,
            "linkname": self.linkname,
            "bdf": self.bdf,
            "ip": self.ip
        }

    @staticmethod
    def from_dict(data):
        return NIC(data["netdev"], data["linkname"], data["bdf"], data["ip"])
    
    def __repr__(self):
        return f"DetDev ID: {self.netdev} --- NIC's Link Name: {self.linkname} --- BDF: {self.bdf} --- IP: {self.ip}"

    def __str__(self):
        return self.__repr__()
