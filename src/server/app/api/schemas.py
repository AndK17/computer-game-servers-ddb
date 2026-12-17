from datetime import datetime
from typing import Annotated, Generic, Literal, TypeVar

from pydantic.json_schema import SkipJsonSchema

from pydantic import (
    BaseModel,
    ConfigDict,
    EmailStr,
    Field,
    AwareDatetime,
    AfterValidator,
    model_validator,
)

Id = Annotated[int, Field(strict=True, ge=1, le=2147483647)]
SmallId = Annotated[int, Field(strict=True, ge=1, le=32767)]
Count = Annotated[int, Field(strict=True, ge=0, le=2147483647)]
Port = Annotated[int, Field(strict=True, ge=1, le=65535)]


def validate_big_id(value: str) -> str:
    if int(value) > 9223372036854775807:
        raise ValueError("ID выходит за диапазон bigint")
    return value


BigId = Annotated[
    str, Field(pattern=r"^[1-9][0-9]{0,18}$"), AfterValidator(validate_big_id)
]
Name = Annotated[str, Field(min_length=1, max_length=64)]
Host = Annotated[str, Field(min_length=1, max_length=256)]


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)


def patch_json_schema(schema: dict) -> None:
    schema["minProperties"] = 1
    for field in schema.get("properties", {}).values():
        field.pop("default", None)


class Patch(Input):
    model_config = ConfigDict(json_schema_extra=patch_json_schema)

    @model_validator(mode="before")
    @classmethod
    def nonempty(cls, values: object) -> object:
        if isinstance(values, dict):
            if not values:
                raise ValueError("Укажите изменённые поля")
            for field, value in values.items():
                if value is None and field not in ("started_at", "finished_at"):
                    raise ValueError(f"Поле {field} не может быть null")
        return values


class PlayerCreate(Input):
    nickname: Annotated[str, Field(min_length=1, max_length=32)]
    email: Annotated[EmailStr, Field(max_length=256)]


class PlayerPatch(Patch):
    nickname: Annotated[
        str | SkipJsonSchema[None], Field(min_length=1, max_length=32)
    ] = None
    email: Annotated[EmailStr | SkipJsonSchema[None], Field(max_length=256)] = None


class ServerCreate(Input):
    name: Name
    host: Host
    port: Port
    status_id: SmallId


class ServerPatch(Patch):
    name: Name | SkipJsonSchema[None] = None
    host: Host | SkipJsonSchema[None] = None
    port: Port | SkipJsonSchema[None] = None
    status_id: SmallId | SkipJsonSchema[None] = None


class WorkerCreate(Input):
    host: Host
    port: Port
    model_name: Annotated[str, Field(min_length=1, max_length=128)]
    model_version: Annotated[str, Field(min_length=1, max_length=32)]
    status_id: SmallId


class WorkerPatch(Patch):
    host: Host | SkipJsonSchema[None] = None
    port: Port | SkipJsonSchema[None] = None
    model_name: Annotated[
        str | SkipJsonSchema[None], Field(min_length=1, max_length=128)
    ] = None
    model_version: Annotated[
        str | SkipJsonSchema[None], Field(min_length=1, max_length=32)
    ] = None
    status_id: SmallId | SkipJsonSchema[None] = None


class MatchCreate(Input):
    server_id: Id
    status_id: SmallId
    started_at: AwareDatetime | None = None
    finished_at: AwareDatetime | None = None


class MatchPatch(Patch):
    server_id: Id | SkipJsonSchema[None] = None
    status_id: SmallId | SkipJsonSchema[None] = None
    started_at: AwareDatetime | None = None
    finished_at: AwareDatetime | None = None


class StatsCreate(Input):
    player_id: Id
    result_id: SmallId
    kills: Count
    deaths: Count
    assists: Count
    score: Count


class StatsPatch(Patch):
    result_id: SmallId | SkipJsonSchema[None] = None
    kills: Count | SkipJsonSchema[None] = None
    deaths: Count | SkipJsonSchema[None] = None
    assists: Count | SkipJsonSchema[None] = None
    score: Count | SkipJsonSchema[None] = None


class ReportCreate(Input):
    match_id: BigId
    reported_player_id: Id
    reason_id: SmallId
    comment: Annotated[str, Field(max_length=10000)]


class ReportPatch(Patch):
    reason_id: SmallId | SkipJsonSchema[None] = None
    comment: Annotated[str | SkipJsonSchema[None], Field(max_length=10000)] = None


class Decision(Input):
    worker_id: Id
    action: Literal["start", "reject", "ban"]


class DictionaryPatch(Patch):
    name: Name | SkipJsonSchema[None] = None
    description: Annotated[str | SkipJsonSchema[None], Field(max_length=10000)] = None
    active: bool | SkipJsonSchema[None] = None


class ReasonCreate(Input):
    id: SmallId
    name: Name
    description: Annotated[str, Field(max_length=10000)]
    active: bool = True


class Simulation(Input):
    server_id: Id
    player_ids: Annotated[list[Id], Field(min_length=2, max_length=10)]
    seed: Count

    @model_validator(mode="after")
    def unique(self):
        if len(set(self.player_ids)) != len(self.player_ids):
            raise ValueError("Выберите разных игроков")
        return self


class Exchange(Input):
    region_ids: Annotated[
        list[Annotated[int, Field(strict=True, ge=1, le=3)]],
        Field(min_length=1, max_length=3),
    ]

    @model_validator(mode="after")
    def unique(self):
        if len(set(self.region_ids)) != len(self.region_ids):
            raise ValueError("Регионы не должны повторяться")
        return self


T = TypeVar("T")


class Item(BaseModel, Generic[T]):
    data: T


class Listing(BaseModel, Generic[T]):
    data: list[T]
    total: int
    page: int
    page_size: int


class Player(PlayerCreate):
    id: int
    created_at: datetime
    deleted_at: datetime | None


class Server(ServerCreate):
    id: int
    region_id: int


class Worker(WorkerCreate):
    id: int
    region_id: int


class Match(MatchCreate):
    id: str
    region_id: int


class Stats(StatsCreate):
    id: str
    match_id: str
    region_id: int


class CentralReport(BaseModel):
    id: str
    region_id: int
    reporter_id: int
    reported_player_id: int
    status_id: int
    worker_id: int | None
    reason_id: int
    created_at: datetime
    resolved_at: datetime | None
    comment: str


class CentralReportListItem(CentralReport):
    reason_name: str


class Report(CentralReport):
    match_id: str


class Ban(BaseModel):
    player_id: int
    created_at: datetime
    reason: str


class CentralBan(Ban):
    report_id: str
    region_id: int
    worker_id: int | None


class DictionaryItem(BaseModel):
    id: int
    name: str
    description: str
    created_at: datetime
    deleted_at: datetime | None
    active: bool


class ErrorDetail(BaseModel):
    code: str
    message: str
    fields: dict[str, str] = {}


class ErrorResponse(BaseModel):
    error: ErrorDetail


class RegionRecord(BaseModel):
    id: int
    code: str
    name: str


class PlayerLookup(BaseModel):
    id: int
    nickname: str


class Collection(BaseModel, Generic[T]):
    data: list[T]
    total: int


class HistoryRecord(Stats):
    server_id: int
    match_status_id: int
    started_at: datetime | None
    finished_at: datetime | None


class History(Listing[HistoryRecord]):
    unavailable_regions: list[int]


class ConfirmedContext(BaseModel):
    role: Literal["player", "regional_admin", "central_admin", "analyst"]
    region_id: int | None = None
    player_id: int | None = None
    region_name: str | None = None
    nickname: str | None = None


class SimulationResult(BaseModel):
    match: Match
    participants: list[Stats]


class ExchangeResult(BaseModel):
    region_id: int
    ok: bool
    code: str | None = None
    message: str


class Distribution(BaseModel):
    id: int
    name: str
    count: int


class TopPlayer(BaseModel):
    id: int
    nickname: str
    score: str


class CentralCounts(BaseModel):
    players: int
    workers: int
    active_workers: int
    reports: int
    open_reports: int
    bans: int
    matches: int


class RegionalCounts(CentralCounts):
    pass


class CentralAnalytics(BaseModel):
    source: str
    received_at: datetime
    counts: CentralCounts
    by_status: list[Distribution]
    by_reason: list[Distribution]


class RegionalAnalytics(CentralAnalytics):
    counts: RegionalCounts
    top_players: list[TopPlayer]


class RevokeResult(BaseModel):
    player_id: int
    message: str


class Health(BaseModel):
    status: Literal["ok"]


class NodeHealth(Health):
    node: Literal["central", "eu", "as", "us"]
    checked_at: datetime
