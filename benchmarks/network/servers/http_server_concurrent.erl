-module(http_server_concurrent).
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
        {backlog, 4096},
        {reuseaddr, true},
        {nodelay, true}
    ]),
    {ok, ActualPort} = inet:port(LSock),
    io:format("LISTENING ~p~n", [ActualPort]),
    accept_loop(LSock).

accept_loop(LSock) ->
    case gen_tcp:accept(LSock) of
        {ok, Sock} ->
            Pid = spawn(fun() ->
                receive
                    go ->
                        _ = inet:setopts(Sock, [{nodelay, true}]),
                        serve_http(Sock, <<>>),
                        catch gen_tcp:close(Sock)
                end
            end),
            case gen_tcp:controlling_process(Sock, Pid) of
                ok -> Pid ! go;
                {error, _} -> catch gen_tcp:close(Sock)
            end,
            accept_loop(LSock);
        {error, _} ->
            ok
    end.

rfc9110_date() ->
    {{Y, M, D}, {H, Min, S}} = calendar:universal_time(),
    WDay = element(calendar:day_of_the_week({Y, M, D}),
                   {"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"}),
    Mon = element(M, {"Jan", "Feb", "Mar", "Apr", "May", "Jun",
                      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}),
    io_lib:format("~s, ~2..0w ~s ~4..0w ~2..0w:~2..0w:~2..0w GMT",
                  [WDay, D, Mon, Y, H, Min, S]).

build_response(Status, Body, KeepAlive) ->
    Conn = case KeepAlive of true -> "keep-alive"; false -> "close" end,
    iolist_to_binary([
        "HTTP/1.1 ", Status, "\r\n",
        "Date: ", rfc9110_date(), "\r\n",
        "Server: Erlang-M2/0.1\r\n",
        "Content-Type: text/plain; charset=utf-8\r\n",
        "Content-Length: ", integer_to_list(byte_size(Body)), "\r\n",
        "Connection: ", Conn, "\r\n\r\n",
        Body
    ]).

serve_http(Sock, Buf) ->
    case binary:match(Buf, <<"\r\n\r\n">>) of
        {Pos, 4} ->
            Head = binary:part(Buf, 0, Pos),
            Rest = binary:part(Buf, Pos + 4, byte_size(Buf) - Pos - 4),
            {Resp, KeepAlive} = handle_head(Head),
            case gen_tcp:send(Sock, Resp) of
                ok when KeepAlive -> serve_http(Sock, Rest);
                _ -> ok
            end;
        nomatch ->
            case gen_tcp:recv(Sock, 0) of
                {ok, Chunk} -> serve_http(Sock, <<Buf/binary, Chunk/binary>>);
                {error, _} -> ok
            end
    end.

handle_head(Head) ->
    Lines = binary:split(Head, <<"\r\n">>, [global]),
    case Lines of
        [ReqLine | HdrLines] ->
            case binary:split(ReqLine, <<" ">>, [global]) of
                [Method, Target, Version | _] ->
                    Close0 = (Version =:= <<"HTTP/1.0">>),
                    Close = check_close(HdrLines, Close0),
                    KeepAlive = not Close,
                    case {Method, Target} of
                        {<<"GET">>, <<"/health">>} ->
                            {build_response("200 OK", <<"OK\n">>, KeepAlive), KeepAlive};
                        {<<"GET">>, <<"/">>} ->
                            {build_response("200 OK", <<"Hello from Erlang Concurrent HTTP/1.1 Server!\n">>, KeepAlive), KeepAlive};
                        _ ->
                            {build_response("404 Not Found", <<"Not Found\n">>, KeepAlive), KeepAlive}
                    end;
                _ ->
                    {build_response("400 Bad Request", <<"Bad Request\n">>, false), false}
            end;
        _ ->
            {build_response("400 Bad Request", <<"Bad Request\n">>, false), false}
    end.

check_close([], Close) -> Close;
check_close([H | T], Close) ->
    L = string:lowercase(binary_to_list(H)),
    if
        L =:= "connection: close" -> check_close(T, true);
        L =:= "connection: keep-alive" -> check_close(T, false);
        true -> check_close(T, Close)
    end.
