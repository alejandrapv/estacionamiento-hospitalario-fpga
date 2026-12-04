
module estado_cajon #(
    parameter       EXCLUSIVO_AMBULANCIA = 0,
    parameter [7:0] ID_AMBULANCIA        = 8'hFF,
    parameter       SEG_VERIFICACION     = 10     
)(
    input  wire       clk,
    input  wire       reset,
    input  wire       tick_1s,
    input  wire       presente,        
    input  wire       reservar,       
    input  wire [7:0] id_nuevo,        
    input  wire       cancelar,        
    input  wire       tiempo_agotado,  
    input  wire       acceso_ok,       
    input  wire       acceso_mal,      
    input  wire [7:0] id_detectado,    
    input  wire       atender,         
    output reg  [2:0] estado,
    output reg  [7:0] id_reserva,      
    output reg  [7:0] id_intruso      
);

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

   
    localparam [7:0] ID_LIBRE = EXCLUSIVO_AMBULANCIA ? ID_AMBULANCIA : 8'h00;

    reg [4:0] seg_verif;   

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            estado     <= DISPONIBLE;
            id_reserva <= ID_LIBRE;
            id_intruso <= 8'h00;
            seg_verif  <= 5'd0;
        end
        else begin
            case (estado)

                DISPONIBLE: begin
                    if (presente) begin
                        if (EXCLUSIVO_AMBULANCIA) begin
                            
                            estado    <= VERIFICANDO;
                            seg_verif <= 5'd0;
                        end
                        else begin
                            
                            estado     <= OCUPADO;
                            id_reserva <= 8'h00;
                        end
                    end
                    else if (reservar && !EXCLUSIVO_AMBULANCIA) begin
                        estado     <= RESERVADO;
                        id_reserva <= id_nuevo;
                    end
                end

               
                RESERVADO: begin
                    if (presente) begin
                        
                        estado    <= VERIFICANDO;
                        seg_verif <= 5'd0;
                    end
                    else if (cancelar || tiempo_agotado) begin
                        
                        estado     <= DISPONIBLE;
                        id_reserva <= ID_LIBRE;
                    end
                end

        
                VERIFICANDO: begin
                    if (!presente) begin
                        
                        if (EXCLUSIVO_AMBULANCIA)
                            estado <= DISPONIBLE;
                        else
                            estado <= RESERVADO;   
                    end
                    else if (acceso_ok) begin
                        estado <= OCUPADO;
                        if (id_detectado == ID_AMBULANCIA)
                            id_reserva <= ID_AMBULANCIA;   
                    end
                    else if (acceso_mal) begin
                        estado     <= ALERTA;              
                        id_intruso <= id_detectado;
                    end
                    else if (tick_1s) begin
                        if (seg_verif >= SEG_VERIFICACION - 1) begin
                            estado     <= ALERTA;         
                            id_intruso <= 8'h00;
                        end
                        else
                            seg_verif <= seg_verif + 1'b1;
                    end
                end

               
                OCUPADO: begin
                    if (!presente) begin
                        estado     <= DISPONIBLE;
                        id_reserva <= ID_LIBRE;
                    end
                end

               
                ALERTA: begin
                    if (!presente) begin
                        estado     <= DISPONIBLE;
                        id_reserva <= ID_LIBRE;
                        id_intruso <= 8'h00;
                    end
                    else if (atender) begin
                      
                        estado     <= OCUPADO;
                        id_reserva <= id_intruso;
                    end
                end

                default: estado <= DISPONIBLE;
            endcase
        end
    end

endmodule
