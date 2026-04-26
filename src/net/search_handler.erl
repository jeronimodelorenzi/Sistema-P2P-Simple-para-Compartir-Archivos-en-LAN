%%--------------------------------------------------------------------
%% @doc
%% Módulo encargado de procesar solicitudes de búsqueda de archivos.
%%
%% Este módulo maneja mensajes SEARCH_REQUEST recibidos por TCP desde
%% otros nodos de la red P2P. Busca coincidencias en los archivos
%% compartidos localmente y responde con SEARCH_RESPONSE por cada match.
%%
%% Formato esperado: "SEARCH_REQUEST <ID_emisor> <patrón>"
%% Formato de respuesta: "SEARCH_RESPONSE <mi_ID> <nombre_archivo> <tamaño>"
%%--------------------------------------------------------------------
-module(search_handler).
-export([process/2]).

%%--------------------------------------------------------------------
%% @doc
%% Elimina los caracteres \n y \r del final de una cadena.
%%
%% @spec strip_crlf(Str :: string()) -> string()
%% @param Str Cadena con posible terminación en salto de línea.
%% @return Cadena sin \n ni \r al final.
%%--------------------------------------------------------------------
strip_crlf(Str) -> strip_crlf_rev(lists:reverse(Str)).

strip_crlf_rev([$\n | T]) -> strip_crlf_rev(T);
strip_crlf_rev([$\r | T]) -> strip_crlf_rev(T);
strip_crlf_rev(L)         -> lists:reverse(L).

%%--------------------------------------------------------------------
%% @doc
%% Convierte un binario de tipo <<"SEARCH_REQUEST Id Patrón">> en una tupla
%% {Id, Patron}. Quita los caracteres de salto de línea del patrón.
%%
%% @spec parse(Bin :: binary()) -> {Id :: string(), Pattern :: string()}
%% @param Bin Binario con el mensaje SEARCH_REQUEST.
%% @return Tupla con el ID del emisor y el patrón de búsqueda.
%%--------------------------------------------------------------------
parse(Bin) ->
    %% <<"SEARCH_REQUEST Id Patrón\n">>
    [<<"SEARCH_REQUEST">>, IdBin, PatternBin] =
        binary:split(Bin, <<" ">>, [global]),

    Pattern = strip_crlf(binary_to_list(PatternBin)),
    {binary_to_list(IdBin), Pattern}.

%%--------------------------------------------------------------------
%% @doc
%% Procesa una solicitud de búsqueda desde un cliente.
%% 1. Parsea la línea de entrada para obtener el patrón de búsqueda.
%% 2. Consulta archivos locales que coincidan con el patrón.
%% 3. Envía una respuesta por cada coincidencia al socket remoto.
%% 4. Cierra la conexión.
%%
%% @spec process(LineBin :: binary(), Socket :: socket()) -> ok
%% @param LineBin Binario con la línea de solicitud TCP.
%% @param Socket Socket TCP de donde llegó la solicitud.
%% @return ok
%%--------------------------------------------------------------------
process(LineBin, Socket) ->
    
    %% 1) Parsear línea
    {_IdEmitter, Pattern} = parse(LineBin),

    Matches = shared_files:match(Pattern),
    
    MyId = self_id:get(), %% Si no estamos conectados y alguien busca, da error
    %% 3) Responder cada match
    lists:foreach(
        fun({Name, Size}) ->
              Packet = io_lib:format(
                         "SEARCH_RESPONSE ~s ~s ~B\n",
                         [MyId, Name, Size]),
              case gen_tcp:send(Socket, iolist_to_binary(Packet)) of
                  ok ->
                      %io:format("Enviado: ~s", [Packet]);
                      io:format("");
                  {error, Reason} ->
                      io:format("Fallo send: ~p~n>", [Reason])
              end
        end,
        Matches),

    %% 4) Cerrar la conexión
    gen_tcp:close(Socket),
    ok.