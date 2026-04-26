%%--------------------------------------------------------------------
%% @doc
%% Módulo encargado de realizar la descarga de archivos desde otros nodos.
%%
%% Funcionalidades:
%%  - Consulta información de nodos registrados.
%%  - Envía solicitudes de descarga.
%%  - Recibe archivos completos o por partes.
%%--------------------------------------------------------------------
-module(download_client).
-export([download_from_node/2]).
-define(CODE_NOTFOUND, 112).
-define(CODE_SINGLE, 101).
-define(CODE_CHUNK, 111).
-define(MAX_CHUNK, 4*1024*1024).

%%--------------------------------------------------------------------
%% @doc
%% Descarga un archivo desde un nodo especifico
%%
%% @spec download_from_node(FileName :: string(), NodeId :: string()) -> ok 
%% @param FileName Nombre del archivo que se desea descargar.
%% @param NodeId ID del nodo desde el cual se desea descargar el archivo.
%% @return ok
%%--------------------------------------------------------------------
download_from_node(FileName, NodeId) ->
    %% Obtener información del nodo desde el registry
    case get_node_info(NodeId) of
        {ok, {Ip, Port}} ->
            io:format("Conectando a nodo ~s (~p:~p)...~n", [NodeId, Ip, Port]),
            download_file_from_node(FileName, NodeId, Ip, Port);
        {error, not_found} ->
            io:format("Error: Nodo '~s' no encontrado en el registro~n", [NodeId]);
        {error, Reason} ->
            io:format("Error al obtener información del nodo: ~p~n", [Reason])
    end.

%%--------------------------------------------------------------------
%% @doc
%% Obtiene la IP y puerto de un nodo desde node_registry.
%%
%% @spec get_node_info(NodeId :: string()) -> {ok, {inet:ip_address(), inet:port_number()}}
%% @param NodeId ID del nodo del cual se quiere obtener IP y puerto.
%% @return {ok, {Ip :: {byte(), byte(), byte(), byte()}, Port :: integer()}}
%%--------------------------------------------------------------------
get_node_info(NodeId) ->
    node_registry ! {get_all_nodes, self()},
    receive
        Nodes when is_list(Nodes) ->
            case lists:keyfind(NodeId, 1, Nodes) of
                {NodeId, Ip, Port} -> {ok, {Ip, Port}};
                false -> {error, not_found}
            end;
        _Other ->
            {error, registry_error}
    after 1000 ->
        {error, timeout}
    end.

%%--------------------------------------------------------------------
%% @doc
%% Realiza la descarga del archivo desde el nodo especificado.
%%
%% @spec download_file_from_node(FileName :: string(), NodeId :: string(), Ip :: tuple(), Port :: integer()) -> ok
%% @param FileName Nombre del archivo a descargar.
%% @param NodeId ID del nodo.
%% @param Ip Dirección IP del nodo.
%% @param Port Puerto TCP del nodo.
%% @return ok
%%--------------------------------------------------------------------
download_file_from_node(FileName, _NodeId, Ip, Port) ->
    {ok, Socket} = gen_tcp:connect(Ip, Port, [binary, {active, false}],5000),
    %% Construir y enviar solicitud
    FileNameBinary = list_to_binary(FileName),
    %% NodeIdBinary = list_to_binary(NodeId),
    Req = iolist_to_binary(["DOWNLOAD_REQUEST ", FileNameBinary, "\n"]), %%  " ", NodeIdBinary, 
    gen_tcp:send(Socket, Req),
    spawn(fun()->receive_file(Socket, FileName) end),
    io:format(">> enviados ~p bytes: ~p~n", [byte_size(Req), Req]).

%%--------------------------------------------------------------------
%% @doc
%% Recibe respuesta del servidor y decide cómo continuar según el código recibido.
%%
%% @spec receive_file(Socket :: port(), FileName :: string()) -> ok 
%% @param Socket Socket TCP conectado con el nodo.
%% @param FileName Nombre del archivo solicitado.
%% @return ok
%%--------------------------------------------------------------------
receive_file(Socket, FileName) ->
    %% Leer primer byte para código
    <<Code:8>> = recv_exact(Socket, 1),
    io:format("Recibiendo archivo. Codigo: ~p~n", [Code]),

    case Code of
        112 -> 
            %% Si el código es 112, significa que el archivo no fue encontrado
            io:format("Error: Archivo no encontrado en el nodo.~n>"),
            {error, not_found};

        ?CODE_SINGLE -> 
            %% Si es código 101 (archivos completos), manejamos como archivo único
            handle_single(Socket, FileName);

        _ -> 
            %% Si recibimos un código inesperado, reportamos error
            io:format("Codigo inesperado recibido: ~p~n>", [Code]),
            {error, unexpected_code}
    end.

%%--------------------------------------------------------------------
%% @doc
%% Maneja archivos en modo SINGLE (≤ 4MB) o CHUNKED (> 4MB).
%%
%% @spec handle_single(Socket :: port(), FileName :: string()) -> ok
%% @param Socket Socket TCP abierto.
%% @param FileName Nombre del archivo solicitado.
%% @return ok si el archivo fue guardado correctamente.
%%--------------------------------------------------------------------
handle_single(Socket, FileName) ->
    %% Leemos SIEMPRE 4 bytes: tamaño total del archivo
    <<Total:32/big>> = recv_exact(Socket, 4),

    if  Total =< ?MAX_CHUNK ->
            %% -------  MODO SINGLE  -------
            io:format("Modo SINGLE. Tamaño total: ~p bytes~n", [Total]),
            Data = recv_exact(Socket, Total),
            Target = filename:join("descargas", FileName),
            file:write_file(Target, Data),
            io:format("Archivo guardado en ~s (~p bytes).~n>", [Target, Total]),
            ok;

        true ->
            %% -------  MODO CHUNKED  -------
            %% Leemos 4 bytes extra con el tamaño estándar del chunk
            <<StdChunk:32/big>> = recv_exact(Socket, 4),
            io:format("Modo CHUNKED. Total: ~p, stdChunk: ~p~n>", [Total, StdChunk]),
            gather_chunks(Socket, Total, [], FileName)
    end.

%%--------------------------------------------------------------------
%% @doc
%% Recibe bloques individuales de archivo y los acumula.
%%
%% @spec gather_chunks(Socket :: port(), Remaining :: integer(), Acc :: list(), FileName :: string()) -> ok
%% @param Socket Socket TCP.
%% @param Remaining Bytes restantes por recibir.
%% @param Acc Acumulador de chunks recibidos.
%% @param FileName Nombre del archivo destino.
%% @return ok
%%--------------------------------------------------------------------
gather_chunks(_, Remaining, Acc, FileName) when Remaining =< 0 ->
    assemble_chunks(Acc, FileName);
gather_chunks(Socket, Remaining, Acc, FileName) ->
    %% Leemos código del mensaje
    <<?CODE_CHUNK:8>> = recv_exact(Socket, 1),
    %% Metadatos del chunk
    <<Idx:16/big, ChunkLen:32/big>> = recv_exact(Socket, 6),
    Chunk = recv_exact(Socket, ChunkLen),
    io:format("   • Chunk ~p recibido (~p bytes)~n", [Idx, ChunkLen]),
    gather_chunks(Socket, Remaining - ChunkLen, [{Idx, Chunk}|Acc], FileName).

%%--------------------------------------------------------------------
%% @doc
%% Une todos los chunks en orden y guarda el archivo final.
%%
%% @spec assemble_chunks(Chunks :: list(), FileName :: string()) -> ok
%% @param Chunks Lista de tuplas {Idx, Data}.
%% @param FileName Nombre del archivo final.
%% @return Data :: binary()
%%--------------------------------------------------------------------
assemble_chunks(Chunks, FileName) ->
    Sorted = lists:keysort(1, Chunks),
    Binary = lists:foldl(fun({_I, C}, Acc) -> <<Acc/binary, C/binary>> end, <<>>, Sorted),
    Target = filename:join("descargas", FileName),
    ok = file:write_file(Target, Binary),
    io:format("Archivo completo guardado en ~s (~p bytes).~n>",
              [Target, byte_size(Binary)]).

%%--------------------------------------------------------------------
%% @doc
%% Recibe N bytes desde el socket.
%%
%% @spec recv_exact(Socket :: port(), N :: integer(), Timeout :: integer()) -> binary()
%% @param Socket Socket TCP.
%% @param N Cantidad exacta de bytes a recibir.
%% @param Timeout Tiempo máximo en milisegundos.
%%--------------------------------------------------------------------
recv_exact(Socket, N) ->
    recv_exact(Socket, N, 5000). %% 5 segundos por defecto

recv_exact(Socket, N, Timeout) ->
    case gen_tcp:recv(Socket, N, Timeout) of
        {ok, Data} when byte_size(Data) =:= N ->
            Data;
        {ok, Part} ->
            Rest = recv_exact(Socket, N - byte_size(Part), Timeout),
            <<Part/binary, Rest/binary>>;
        {error, timeout} ->
            io:format("Timeout durante la recepción de datos (~p bytes restantes)~n>", [N]),
            exit(timeout);
        {error, closed} ->
            io:format("Conexión cerrada por el servidor inesperadamente.~n>"),
            exit({recv_error, closed});
        {error, Reason} ->
            io:format("Error durante la transferencia: ~p~n>", [Reason]),
            exit({recv_error, Reason})
    end.