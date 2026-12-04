
module generador_mensajes #(
    parameter N = 4
)(
    input  wire           clk,
    input  wire           reset,
    input  wire           tick_1s,
    input  wire [3*N-1:0] estados,
    input  wire [8*N-1:0] ids_reserva,
    input  wire [8*N-1:0] ids_intruso,
    input  wire [6*N-1:0] restantes,
    input  wire           rechazo,
    input  wire [2:0]     rechazo_cajon,
    input  wire [7:0]     rechazo_motivo,
    input  wire [3:0]     autos_dentro,
    input  wire [3:0]     lugares_libres,
    input  wire           enviar_todo,    
    input  wire           tx_ocupado,
    output reg  [7:0]     tx_dato,
    output reg            tx_iniciar
);

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

    localparam G_ELEGIR        = 2'd0;
    localparam G_ENVIAR        = 2'd1;
    localparam G_ESPERA_INICIO = 2'd2;
    localparam G_ESPERA_FIN    = 2'd3;

    
    function [7:0] hex_ascii;          
        input [3:0] v;
        begin
            if (v < 4'd10) hex_ascii = 8'h30 + v;
            else           hex_ascii = 8'h37 + v;
        end
    endfunction

    function [7:0] letra_estado;
        input [2:0] e;
        begin
            case (e)
                DISPONIBLE:  letra_estado = "D";
                RESERVADO:   letra_estado = "R";
                VERIFICANDO: letra_estado = "V";
                OCUPADO:     letra_estado = "O";
                ALERTA:      letra_estado = "A";
                default:     letra_estado = "?";
            endcase
        end
    endfunction
    
    reg [N-1:0]   pend_e;       
    reg [N-1:0]   pend_a;       
    reg [N-1:0]   pend_t;        
    reg           pend_x;        
    reg           pend_p;       
    reg [2:0]     x_cajon;
    reg [7:0]     x_motivo;
    reg [3*N-1:0] estados_prev;
    reg [3:0]     autos_prev;

    reg [7:0] buffer [0:5];
    reg [2:0] largo;
    reg [2:0] idx;
    reg [1:0] g_est;

    reg     hay_e, hay_a, hay_t;
    reg [2:0] k_e, k_a, k_t;
    integer j;

    always @(*) begin
        hay_e = 1'b0;  k_e = 3'd0;
        hay_a = 1'b0;  k_a = 3'd0;
        hay_t = 1'b0;  k_t = 3'd0;
        for (j = N-1; j >= 0; j = j - 1) begin    
            if (pend_e[j]) begin hay_e = 1'b1; k_e = j; end
            if (pend_a[j]) begin hay_a = 1'b1; k_a = j; end
            if (pend_t[j]) begin hay_t = 1'b1; k_t = j; end
        end
    end

    wire [2:0] est_e = estados[3*k_e +: 3];
    wire [7:0] id_e  = ids_reserva[8*k_e +: 8];
    wire [7:0] id_a  = ids_intruso[8*k_a +: 8];
    wire [5:0] seg_t = restantes[6*k_t +: 6];

   
    integer m;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            pend_e       <= {N{1'b1}};   
            pend_a       <= {N{1'b0}};
            pend_t       <= {N{1'b0}};
            pend_x       <= 1'b0;
            pend_p       <= 1'b1;
            x_cajon      <= 3'd0;
            x_motivo     <= 8'h00;
            estados_prev <= {3*N{1'b0}};
            autos_prev   <= 4'd0;
            largo        <= 3'd0;
            idx          <= 3'd0;
            g_est        <= G_ELEGIR;
            tx_dato      <= 8'hFF;
            tx_iniciar   <= 1'b0;
            for (m = 0; m < 6; m = m + 1)
                buffer[m] <= 8'h00;
        end
        else begin
            tx_iniciar <= 1'b0;

            case (g_est)
                G_ELEGIR: begin
                    idx <= 3'd0;
                    if (pend_x) begin
                        buffer[0] <= "X";
                        buffer[1] <= 8'h31 + x_cajon;
                        buffer[2] <= x_motivo;
                        buffer[3] <= 8'h0A;
                        largo     <= 3'd4;
                        pend_x    <= 1'b0;
                        g_est     <= G_ENVIAR;
                    end
                    else if (hay_a) begin
                        buffer[0] <= "A";
                        buffer[1] <= 8'h31 + k_a;
                        buffer[2] <= hex_ascii(id_a[7:4]);
                        buffer[3] <= hex_ascii(id_a[3:0]);
                        buffer[4] <= 8'h0A;
                        largo     <= 3'd5;
                        pend_a[k_a] <= 1'b0;
                        g_est     <= G_ENVIAR;
                    end
                    else if (hay_e) begin
                        buffer[0] <= "E";
                        buffer[1] <= 8'h31 + k_e;
                        buffer[2] <= letra_estado(est_e);
                        buffer[3] <= hex_ascii(id_e[7:4]);
                        buffer[4] <= hex_ascii(id_e[3:0]);
                        buffer[5] <= 8'h0A;
                        largo     <= 3'd6;
                        pend_e[k_e] <= 1'b0;
                        g_est     <= G_ENVIAR;
                    end
                    else if (pend_p) begin
                        buffer[0] <= "P";
                        buffer[1] <= 8'h30 + autos_dentro;
                        buffer[2] <= 8'h30 + lugares_libres;
                        buffer[3] <= 8'h0A;
                        largo     <= 3'd4;
                        pend_p    <= 1'b0;
                        g_est     <= G_ENVIAR;
                    end
                    else if (hay_t) begin
                        buffer[0] <= "T";
                        buffer[1] <= 8'h31 + k_t;
                        buffer[2] <= 8'h30 + (seg_t / 10);
                        buffer[3] <= 8'h30 + (seg_t % 10);
                        buffer[4] <= 8'h0A;
                        largo     <= 3'd5;
                        pend_t[k_t] <= 1'b0;
                        g_est     <= G_ENVIAR;
                    end
                end

                G_ENVIAR: begin
                    if (!tx_ocupado) begin
                        tx_dato    <= buffer[idx];
                        tx_iniciar <= 1'b1;
                        g_est      <= G_ESPERA_INICIO;
                    end
                end

                G_ESPERA_INICIO: begin           
                    if (tx_ocupado)
                        g_est <= G_ESPERA_FIN;
                end

                G_ESPERA_FIN: begin              
                    if (!tx_ocupado) begin
                        if (idx == largo - 1'b1)
                            g_est <= G_ELEGIR;
                        else begin
                            idx   <= idx + 1'b1;
                            g_est <= G_ENVIAR;
                        end
                    end
                end
            endcase

        
            estados_prev <= estados;
            autos_prev   <= autos_dentro;

            for (m = 0; m < N; m = m + 1) begin
                if (estados[3*m +: 3] != estados_prev[3*m +: 3]) begin
                    pend_e[m] <= 1'b1;
                    if (estados[3*m +: 3] == ALERTA)
                        pend_a[m] <= 1'b1;
                end
                if (tick_1s && (estados[3*m +: 3] == RESERVADO))
                    pend_t[m] <= 1'b1;
            end

            if (autos_dentro != autos_prev)
                pend_p <= 1'b1;

            if (enviar_todo) begin
                pend_e <= {N{1'b1}};
                pend_p <= 1'b1;
            end

            if (rechazo) begin
                pend_x   <= 1'b1;
                x_cajon  <= rechazo_cajon;
                x_motivo <= rechazo_motivo;
            end
        end
    end

endmodule
