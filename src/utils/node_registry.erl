%%--------------------------------------------------------------------
%% @doc
%% Módulo que mantiene un registro local de nodos conocidos en la red P2P.
%%
%% Provee:
%%  - start_link/0: Inicia el proceso y lo registra con el nombre node_registry.
%%  - add_node/3: Agrega un nodo al registro.
%%  - remove_node/1: Elimina un nodo por nombre.
%%  - get_all_nodes/0: Devuelve la lista completa de nodos registrados.
%%--------------------------------------------------------------------
-module(node_registry).

%% Exportamos las funciones a usar desde otros módulos o tests.
-export([start_link/0, add_node/4, get_all_nodes/0, remove_node/1]).

%% Función interna principal que maneja las peticiones.
-export([loop/0]).

-define(TABLE, node_registry).

%%--------------------------------------------------------------------
%% @doc
%% Inicia el proceso que mantiene el registro de nodos.
%% El proceso se registra bajo el nombre node_registry para que pueda ser
%% accedido globalmente desde otros módulos. Además, configura un temporizador para limpiar nodos
%% inactivos automáticamente cada 30 segundos.
%% El estado inicial es un mapa vacío: #{}.
%%
%% @spec start_link() -> ok.
%% @return ok
%%--------------------------------------------------------------------
start_link() ->
    io:format("[node_registry] Iniciando proceso de registro...~n"),
    %State = #{},
    %% El proceso hijo envía periódicamente el mensaje {clean_old_nodes}
    %% cada 30 000 ms para eliminar nodos inactivos.
    register(node_registry,
            spawn(fun() ->
                ets:new(?TABLE, [named_table,public,set,{read_concurrency, true}]),
                timer:send_interval(30000, {clean_old_nodes}),
                loop()
            end)).


%%--------------------------------------------------------------------
%% @doc
%% Agrega un nodo al registro local.
%% Si el nodo ya existía, se reemplaza su IP y puerto.
%% Este mensaje se envía de forma asincrónica (no espera respuesta).
%%
%% @spec add_node(Name :: string(), IP :: tuple(), Port :: integer(), Timestamp :: integer()) -> ok.
%% @param Name Nombre del nodo.
%% @param IP Dirección IP del nodo.
%% @param Port Puerto TCP del nodo.
%% @param Timestamp Tiempo actual.
%% @return ok
%%--------------------------------------------------------------------
add_node(Name, IP, Port, Timestamp) ->
    node_registry ! {add_node, Name, IP, Port, Timestamp}.

%%--------------------------------------------------------------------
%% @doc
%% Devuelve la lista de todos los nodos registrados actualmente.
%% Cada nodo se representa como una tupla {Name, IP, Port}.
%% Esta función es sincrónica: espera una respuesta con la lista.
%%
%% @spec get_all_nodes() -> [{string(), tuple(), integer()}] | timeout.
%% @return Lista de tuplas {Name, IP, Port}, o timeout si no hay respuesta.
%%-------------------------------------------------------------------
get_all_nodes() ->
    node_registry ! {get_all_nodes, self()},
    receive
      Response -> Response
    after 1000 ->
      timeout
    end.

%%--------------------------------------------------------------------
%% @doc
%% Elimina un nodo del registro por su nombre.
%%
%% @spec remove_node(Name :: string()) -> ok.
%% @param Name ID del nodo a eliminar.
%% @return ok.
%%--------------------------------------------------------------------
remove_node(Name) ->
    node_registry ! {remove_node, Name}.

%%--------------------------------------------------------------------
%% @doc
%% Loop principal del proceso node_registry.
%% Mantiene un mapa de nodos con formato:
%%     #{ Name => {IP, Port, Timestamp} }
%% Procesa mensajes para agregar, eliminar, consultar nodos, y limpiar
%% nodos inactivos (que no enviaron HELLO en los últimos 30 segundos).
%%
%% @spec loop(Map :: map()) -> no_return().
%% @param Map Mapa actual de nodos registrados.
%% @return nunca retorna (proceso infinito).
%%--------------------------------------------------------------------
loop() -> %Map
    receive
      {add_node, Name, IP, Port, Timestamp} ->
        %% io:format("[node_registry] Agregando nodo ~p~n", [Name]),
        %NewMap = Map#{Name => {IP, Port, Timestamp}},
        ets:insert(?TABLE, {Name, IP, Port, Timestamp}),
        loop();
      {get_all_nodes, Pid} ->
        %io:format("[node_registry] Enviando lista de nodos a ~p~n", [Pid]),
        %NodeList = [{Name, IP, Port} || {Name, {IP, Port, _Timestamp}} <- maps:to_list(Map)],
        Raw = ets:tab2list(?TABLE),
        NodeList = [{N,I,P} || {N,I, P, _Ts} <- Raw],
        Pid ! NodeList,
        loop();
      {remove_node, Name} ->
        %% io:format("[node_registry] Eliminando nodo ~p~n", [Name]),
        %NewMap = maps:remove(Name, Map),
        ets:delete(?TABLE,Name),
        loop();
      {clean_old_nodes} ->
        Now = erlang:monotonic_time(millisecond),
        All = ets:tab2list(?TABLE),
        [ets:delete(?TABLE, N) || {N, _Ip, _Port, Ts} <- All, Now - Ts > 30000],
        %NewMap = maps:filter(fun(_Key, {_Ip, _Port, Timestamp}) ->
        %                   Now - Timestamp =< 30000
        %               end, Map),
        loop()
    end.