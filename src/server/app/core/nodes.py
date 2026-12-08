from typing import Literal

Node = Literal["central", "eu", "as", "us"]
NODES: dict[int, Node] = {1: "eu", 2: "as", 3: "us"}
