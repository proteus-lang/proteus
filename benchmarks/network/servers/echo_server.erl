-module(echo_server).
-export([main/1]).

main(Args) ->
    Port = case Args of
        [P | _] -> list_to_integer(atom_to_list(P));
        [] -> 0
    end,
    {ok, LSock} = gen_tcp:listen(Port, [
        binary,
        {ip, {127, 0, 0, 1}},
        {active, false},
        {packet, 0},
        {reuseaddr, true},
        {nodelay, true}
    ]),
    {ok, ActualPort} = inet:port(LSock),
    io:format("LISTENING ~p~n", [ActualPort]),
    accept_loop(LSock).

accept_loop(LSock) ->
    case gen_tcp:accept(LSock) of
        {ok, Sock} ->
            _ = inet:setopts(Sock, [{nodelay, true}]),
            serve_client(Sock),
            catch gen_tcp:close(Sock),
            accept_loop(LSock);
        {error, _} ->
            ok
    end.

serve_client(Sock) ->
    case gen_tcp:recv(Sock, 0) of
        {ok, Data} ->
            case gen_tcp:send(Sock, Data) of
                ok -> serve_client(Sock);
                {error, _} -> ok
            end;
        {error, _} ->
            ok
    end.
