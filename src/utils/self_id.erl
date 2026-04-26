%%--------------------------------------------------------------------
%% @doc
%% Módulo para almacenar y recuperar el ID del nodo local.
%% Utiliza una ETS (Erlang Term Storage) para guardar el ID.
%%
%% Provee:
%% - set/1: Registra el ID del nodo local.
%% - get/0: Recupera el ID registrado del nodo.
%%--------------------------------------------------------------------
-module(self_id).
-export([start/0, set/1, get/0]).
%-export([init/0, loop/1]).

-define(TABLE, self_id).

start() ->
    case ets:info(?TABLE) of
        undefined ->
            ets:new(?TABLE, [named_table, public, set, {read_concurrency, true}]),
            ok;
        _ ->
            ok
    end.

%%--------------------------------------------------------------------
%% @doc
%% Registra el ID del nodo en una tabla ETS nombrada.
%% Si la tabla ya existe, sobrescribirá su contenido.
%%
%% @spec set(Id :: string()) -> ok.
%% @param Id  identificador único del nodo actual.
%% @return ok
%%--------------------------------------------------------------------
set(Id) ->
    %Creamos una tabla en la ets (eralng term storage), para poder acceder 
    % rápidamente y segura a concurrencias
    ets:insert(?TABLE, {id, Id}),
    ok.

% %%--------------------------------------------------------------------
% %% @doc
% %% Obtiene el ID del nodo desde la tabla ETS.
% %%
% %% @spec get() -> string().
% %% @return El ID si está presente, o "????" si no fue registrado.
% %%--------------------------------------------------------------------
get() ->
    case ets:lookup(?TABLE, id) of
        [{id, Id}] -> Id; %si está el id lo devolvemos
        []         -> "????" %en caso contrario devuelve signos de pregunta
    end.


% % SIN ETS
%init() ->
%     Pid = spawn(?MODULE, loop, ["????"]),
%     register(self_id, Pid),
%     ok.

% set(Id) ->
%     self_id ! {set, Id},
%     ok.

% get() ->
%     self_id ! {get, self()},
%     receive
%         {id, Id} -> Id
%     after 1000 ->
%         "????"
%     end.

% loop(Id) ->
%     receive
%         {set, NewId} ->
%             loop(NewId);
%         {get, From} ->
%             From ! {id, Id},
%             loop(Id)
%     end.