%%--------------------------------------------------------------------
%% @doc
%% Módulo encargado de obtener los archivos compartidos por el nodo.
%%
%% Este módulo accede al directorio "compartida" y devuelve una lista
%% con los archivos y sus tamaños.
%%-------------------------------------------------------------------
-module(shared_files).
-export([get_shared_files/0, match/1]).

%%--------------------------------------------------------------------
%% @doc
%% Devuelve la lista de archivos compartidos por el nodo.
%%
%% La función accede al directorio "compartida" y obtiene una lista
%% de tuplas {Nombre, Tamaño} para cada archivo.
%%
%% @spec get_shared_files() -> list({string(), integer()}).
%% @return Lista de tuplas {Nombre, Tamaño} con todos los archivos en "compartida".
%%--------------------------------------------------------------------
get_shared_files() ->
    dir_utils:files_with_sizes("compartida").

%%--------------------------------------------------------------------
%% @doc
%% Filtra archivos compartidos que coincidan.
%%
%% Permite el uso de comodines:
%%   - * por cualquier secuencia de caracteres.
%%   - ? por un único carácter.
%%
%% @spec match(Pattern :: string()) -> list({string(), integer()}).
%% @param Pattern Patrón de búsqueda con comodines.
%% @return Lista de archivos compartidos cuyo nombre coincide con el patrón.
%%--------------------------------------------------------------------
match(Pattern) ->
    Regex = wildcard_to_re(Pattern),
    Files = get_shared_files(),
    [ {Name, Size}
      || {Name, Size} <- Files,
         re:run(Name, Regex, [{capture, none}]) =:= match ].

%%--------------------------------------------------------------------
%% @private
%% Convierte un patrón con comodines estilo shell a una expresión regular.
%%
%% Reglas:
%%   *  → .*
%%   ?  → .
%%
%% También escapa los caracteres especiales para que sean válidos en PCRE.
%%--------------------------------------------------------------------
wildcard_to_re(Str) ->
    Esc = lists:flatmap(fun escape_char/1, Str),
    "^" ++ Esc ++ "$".

escape_char($*)  -> ".*";
escape_char($?)  -> ".";
escape_char($.)  -> "\\.";
escape_char($+)  -> "\\+";
escape_char($")  -> "\\\"";
escape_char('(') -> "\\(";
escape_char(')') -> "\\)";
escape_char('[') -> "\\[";
escape_char(']') -> "\\]";
escape_char('^') -> "\\^";
escape_char('$') -> "\\$";
escape_char('|') -> "\\|";
escape_char($\\) -> "\\\\";
escape_char(C)   -> [C].