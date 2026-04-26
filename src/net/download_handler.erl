%%--------------------------------------------------------------------
%% @doc
%% Módulo encargado de manejar las solicitudes de descarga de archivos desde el servidor TCP.
%% Soporta envíos de archivos en bloque único o en chunks, según su tamaño.
%%
%% El formato esperado para la solicitud es:
%%     <<"DOWNLOAD_REQUEST NombreDeArchivo NodoId">>
%%--------------------------------------------------------------------
-module(download_handler).
-export([process/2]).

-define(CODE_NOT_FOUND, 112).
-define(CODE_SINGLE, 101).
-define(CODE_CHUNK, 111).
-define(MAX_CHUNK_SIZE, 4*1024*1024).

%%--------------------------------------------------------------------
%% @doc
%% Procesa una solicitud de descarga recibida por TCP.
%% 1. Parsea el binario recibido para obtener el nombre del archivo.
%% 2. Intenta leer el archivo desde la carpeta "compartida/".
%% 3. Si el archivo existe, lo envía al cliente (en bloque único o en chunks).
%% 4. Si el archivo no se encuentra, envía un código de error.
%%
%% @spec process(LineBin :: binary(), Socket :: socket()) -> ok
%% @param LineBin Binario recibido con la solicitud de descarga.
%% @param Socket Socket TCP abierto con el cliente.
%% @return ok
%%--------------------------------------------------------------------
process(LineBin, Socket) ->
    case parse_request(LineBin) of
        {ok, FileName, _} ->
            io:format("Filename: ~p~n", [FileName]),
            SharedPath = filename:join("compartida", string:trim(FileName)),
            case file:read_file(SharedPath) of
                {ok, Data} ->
                    io:format("Archivo encontrado, enviando...~n"),
                    send_file(Socket, Data);
                {error, _Reason} ->
                    io:format("Error al encontrar el archivo: ~p~n", [_Reason]),
                    gen_tcp:send(Socket, <<?CODE_NOT_FOUND>>)
            end;
        {error, _Reason} ->
            gen_tcp:send(Socket, <<?CODE_NOT_FOUND>>)
    end.

%%--------------------------------------------------------------------
%% @doc
%% Parsea el binario recibido en formato <<"DOWNLOAD_REQUEST Archivo NodoId">>.
%%
%% Devuelve {ok, Archivo, NodoId} si es exitoso; de lo contrario {error, bad_format}.
%% @spec parse_request(LineBin :: binary()) -> {ok, FilaName :: string(), NodeId :: string()} | {error, atom()}
%% @param LineBin Binario recibido por TCP con la solicitud.
%% @return {ok, Archivo, NodoId}
%%--------------------------------------------------------------------
parse_request(LineBin) ->
    %% Esperamos ASCII: "DOWNLOAD_REQUEST " ++ FileName ++ " " ++ NodeId\n
    %io:format("~p~n", LineBin),
    case binary:split(LineBin, <<" ">>, [global]) of
        % [<<"DOWNLOAD_REQUEST">>, FileBin, NodeBin] ->
        %     %io:format("request parseada: ~p~n", []),
        %     {ok, binary_to_list(FileBin), binary_to_list(NodeBin)};
        [<<"DOWNLOAD_REQUEST">>, FileBin] ->
            %io:format("request parseada: ~p~n", []),
            {ok, binary_to_list(FileBin),""};
        _ ->
            io:format("Error al parsear la request:"),
            io:format("~p~n>", [binary_to_list(binary:split(LineBin, <<" ">>, [global]))]),
            {error, bad_format}
    end.

%%--------------------------------------------------------------------
%% @doc
%% Envía el contenido de un archivo al cliente por TCP.
%% Si el tamaño es menor o igual a 4MB, se envía en un solo bloque.
%% Si el archivo excede ese tamaño, se inicia negociación y se envía por partes (chunks).
%%
%% @spec send_file(Socket :: socket(), Data :: binary()) -> ok
%% @param Socket Socket TCP con el cliente.
%% @param Data Contenido binario del archivo a enviar.
%% @return ok
%%--------------------------------------------------------------------
send_file(Socket, Data) when byte_size(Data) =< ?MAX_CHUNK_SIZE ->
    Size = byte_size(Data),
    Header = <<?CODE_SINGLE:8, Size:32/big>>,
    case gen_tcp:send(Socket, <<Header/binary, Data/binary>>) of
        ok -> ok;
        {error, closed} ->
            io:format("Cliente desconectado antes o durante el envío de bloque único~n"),
            exit(client_disconnected);
        {error, Reason} ->
            io:format("Error al enviar archivo en bloque único: ~p~n", [Reason]),
            exit({send_error, Reason})
    end;
send_file(Socket, Data) ->
    Total = byte_size(Data),
    Standard = ?MAX_CHUNK_SIZE,
    Header0 = <<?CODE_SINGLE:8, Total:32/big, Standard:32/big>>,
    case gen_tcp:send(Socket, Header0) of
        ok -> send_chunks(Socket, Data, 0);
        {error, closed} ->
            io:format("Cliente desconectado antes de iniciar envío en chunks~n"),
            exit(client_disconnected);
        {error, Reason} ->
            io:format("Error al enviar header de chunks: ~p~n", [Reason]),
            exit({send_error, Reason})
    end.

%%--------------------------------------------------------------------
%% @doc
%% Fragmenta y envía el archivo en múltiples chunks al cliente,
%% cada uno con un índice de secuencia para reensamblado.
%%
%% @spec send_chunks(Socket :: socket(), <<>>: binary(), Index :: non_neg_integer()) -> ok
%% @param Socket Socket TCP del cliente.
%% @param <<>> Datos restantes del archivo a enviar.
%% @param Index Número de chunk actual.
%% @return ok
%%--------------------------------------------------------------------
send_chunks(_Socket, <<>>, _Index) -> ok;
send_chunks(Socket, Rest, Index) ->
    Chunk = binary:part(Rest, 0, min_f(byte_size(Rest), ?MAX_CHUNK_SIZE)),
    Remaining = binary:part(Rest, byte_size(Chunk), byte_size(Rest) - byte_size(Chunk)),
    ChunkSize = byte_size(Chunk),
    %% Mensaje: <CODE_CHUNK><Index:16><ChunkSize:32><Chunk>
    Msg = <<?CODE_CHUNK:8, Index:16/big, ChunkSize:32/big, Chunk/binary>>,
    case gen_tcp:send(Socket, Msg) of
        ok ->
            send_chunks(Socket, Remaining, Index + 1);
        {error, closed} ->
            io:format("Cliente desconectado durante la descarga (chunk ~p)~n", [Index]),
            exit(client_disconnected);
        {error, Reason} ->
            io:format("Error al enviar chunk ~p: ~p~n", [Index, Reason]),
            exit({send_error, Reason})
    end.

%%--------------------------------------------------------------------
%% @doc
%% Devuelve el menor de los dos valores.
%%
%% @spec min_f(A :: integer(), B :: integer()) -> integer()
%% @param A Primer valor.
%% @param B Segundo valor.
%% @return Mínimo entre A y B.
%%--------------------------------------------------------------------
min_f(A, B) when A =< B -> A;
min_f(_, B) -> B.
