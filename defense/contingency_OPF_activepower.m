clear; clc;

%% =========================================================
%  Emergency OPF after islanding + MATPOWER power flow
%  与 resistance_network(1).m 统一设备节点、容量、负荷、风光序列、储能/氢初始容量
%  说明：本程序仍采用第二个程序的“解列拓扑 + runpf 电压计算”框架，
%        但把能源设备参数统一到第一个程序，并补充能源设备出力图和失负荷率图。
%% =========================================================

%% ============== 1) 选择要跑哪种解列拓扑 ==============
% case_id = 1 -> 拓扑1
% case_id = 2 -> 拓扑2
case_id = 2;

T = 24;
dt_h = 1;
nb = 28;

% MATPOWER 基准
baseKV_kV = 0.38;
baseMVA   = 0.5;

% 与第一个程序统一：功率因数、总负荷时序、负荷权重
pf_load = 0.96;
totalLoad_kW = 1.6*[175 212 168 170 190 189 220 235 187 166 178 101 105 120 232 251 212 220 196 176 189 199 189 174];
load_weight = [3 4 6 3 2 3 4 3 2 3 3 2 3 2 2 5 3 3 2 2 2 2 2 2 1 1 1 1]';
loadScale = ones(1,T);
Pd_full_kW = load_weight/sum(load_weight) * totalLoad_kW .* loadScale;   % nb x T
Qd_full_kVar = Pd_full_kW * tan(acos(pf_load));

% 与第一个程序统一：负荷分级
CriticalBus  = [19 20 23 24 25];
RelBus       = [5 6 7 8 9 16 17 18 28];
NonCriticalBus = [1 2 3 4 10 11 12 13 14 15 21 22 26 27]; %#ok<NASGU>

% 与第一个程序统一：设备节点
WT_nodes   = [1 15];
PV_nodes   = [21 26];
DG_nodes   = [20 25];
BESS_nodes = [9 28];
H_nodes    = [15 22];
EB_nodes   = 19;

% 与第一个程序统一：风光可用功率
WT1_av_kW = [20 18 16 23 24 19 17 18 17 19 17 16 15 19 25 26 17 18 19 18 17 16 15 14];
WT2_av_kW = [21 17 16 21 24 21 18 16 9 18 17 16 15 14 20 25 16 17 17 17 16 15 14 14];
PV1_av_kW = [10 11 10 12 13 7 12 7 6 8 10 12 12 10 8 12 14 12 10 10 14 11 12 10];
PV2_av_kW = [10 10 13 14 9 11 12 9 5 7 9 10 10 9 7 14 13 11 9 8 9 9 12 11];

% 与第一个程序统一：柴油机
DG_Pmax_kW = 50;
DG_Pmin_kW = 0;

% 与第一个程序统一：储能
BESS_Pch_max_kW  = 80*ones(2,1);
BESS_Pdis_max_kW = 80*ones(2,1);
BESS_Emax_kWh = 240*ones(2,1);
BESS_Emin_kWh = 20*ones(2,1);
BESS_terminal_min_kWh = [20; 20];
BESS_E0_kWh = 240*ones(2,1);
eta_ch  = 0.90;
eta_dis = 0.90;

% 与第一个程序统一：氢系统
Pel_max_kW = 50;
Pfc_max_kW = 60;
Hmax_kWh   = 1200;
Hmin_kWh   = 50;
H_terminal_min_kWh = [50; 50];
H0_kWh     = 1200;
eta_el = 0.70;
eta_fc = 0.65;

% 与第一个程序统一：电锅炉与室温模型
Tout_C = -10 + [-1 0 1 0 -1 -2 -1 0 1 2 2 1 0 -1 -2 -2 -1 0 1 1 0 -1 -1 0];
Tin0_C = 22;
Tmin_C = 20;
Tmax_C = 26;
EB_Pmax_kW = 120;
eta_EB = 0.95;
gamma_DG_heat = 0.25;
a_T = 0.96;
b_T = 0.02;

% 线路参数：沿用第二程序的 MATPOWER 潮流口径
R_perLine_ohm = 0.02;
X_perLine_ohm = 0.015;
line_rate_kW  = 300;

% 重点关注节点
focus_buses = [19 20 23 24 25];

%% ============== 2) 解列拓扑 ==============
% 注意：第二程序中存在 12-20 这条线，它不是第一个程序原始 line 表中的支路。
% 若 12-20 是新增联络线/应急联络开关，则保留；若要求严格与第一个程序支路集合完全一致，应删除并重新划分孤岛。
if case_id == 1
    case_name = 'Topo1_islanding';
    islands = { ...
        [1 2 3 4 10], ...
        [13 14 15], ...
        [21 22 23 24 25], ...
        [5 6 7 8 9 11 12 16 17 18 19 20 26 27 28] ...
    };
    slack_of_island = [1, 15, 25, 20];
    line = [ ...
        1 2; 2 3; 3 4; 3 10; ...
        13 14; 14 15; ...
        21 22; 22 23; 23 24; 24 25; ...
        5 6; 6 7; 7 8; 8 9; 11 12; ...
        6 16; 16 17; 17 18; 18 19; 19 20; ...
        12 20; ...
        18 26; 26 27; 27 28 ...
    ];
elseif case_id == 2
    case_name = 'Topo2_islanding';
    islands = { ...
        1:20, ...
        [21 22], ...
        [23 24 25], ...
        [26 27], ...
        [28] ...
    };
    slack_of_island = [20, 21, 25, 26, 28];
    line = [ ...
        1 2; 2 3; 3 4; 4 5; 5 6; 6 7; 7 8; 8 9; ...
        3 10; 10 11; 11 12; 12 13; 13 14; 14 15; ...
        6 16; 16 17; 17 18; 18 19; 19 20; ...
        12 20; ...
        21 22; ...
        23 24; 24 25; ...
        26 27 ...
    ];
else
    error('case_id 只能为 1 或 2');
end

nl = size(line,1);

%% ============== 3) MATPOWER 参数 ==============
Zbase_ohm = (baseKV_kV^2) / baseMVA;
r_pu = (R_perLine_ohm * ones(nl,1)) / Zbase_ohm;
x_pu = (X_perLine_ohm * ones(nl,1)) / Zbase_ohm;
rateA_MVA = (line_rate_kW/1000) * ones(nl,1);

BUS_I=1; BUS_TYPE=2; PD=3; QD=4; VM=8; VA=9; BASE_KV=10; VMAX=12; VMIN=13;
F_BUS=1; T_BUS=2; BR_R=3; BR_X=4; BR_B=5; RATE_A=6; RATE_B=7; RATE_C=8; BR_STATUS=11;
GEN_BUS=1; PG=2; QG=3; QMAX=4; QMIN=5; VG=6; MBASE=7; GEN_STATUS=8; PMAX=9; PMIN=10;
PF_col = 14; QF_col = 15; PT_col = 16; QT_col = 17;

mpopt = mpoption('verbose',0,'out.all',0,'pf.nr.max_it',50,'pf.tol',1e-8);

%% ============== 4) 输出容器 ==============
Vm_pu = nan(nb,T);
PF_kW   = nan(nl,T);
QF_kVar = nan(nl,T);
PT_kW   = nan(nl,T);
QT_kVar = nan(nl,T);

branch_label = strings(nl,1);
for l = 1:nl
    branch_label(l) = sprintf('%d-%d', line(l,1), line(l,2));
end

% 负荷与失负荷
Pd_serv_v = zeros(nb,T);
Shed_v    = zeros(nb,T);

% 能源设备出力/耗电，全部统一为 nb x T，便于和第一个程序画图口径一致
P_wt_v  = zeros(nb,T);
P_pv_v  = zeros(nb,T);
P_dg_v  = zeros(nb,T);
P_ch_v  = zeros(nb,T);
P_dis_v = zeros(nb,T);
Pfc_v   = zeros(nb,T);
Pel_v   = zeros(nb,T);
P_EB_v  = zeros(nb,T);

E_bess_v = zeros(nb,T+1);
H_v      = zeros(nb,T+1);
Tin_v    = zeros(1,T+1);

E_state = BESS_E0_kWh(:);
H_state = H0_kWh*ones(2,1);
Tin_v(1) = Tin0_C;
E_bess_v(BESS_nodes,1) = E_state;
H_v(H_nodes,1) = H_state;

%% ============== 5) 主循环：先做岛内功率分配，再 runpf 求电压 ==============
for t = 1:T

    % 先按室温模型估算电锅炉最低需求；若供能不足，后续允许被削减
    Tin_pred_noheat = a_T*Tin_v(t) + (1-a_T)*Tout_C(t);
    P_EB_req = max(0, (Tmin_C - Tin_pred_noheat)/(b_T*eta_EB));
    P_EB_req = min(EB_Pmax_kW, P_EB_req);

    for k = 1:numel(islands)
        S = islands{k}(:);    
        slack_bus = slack_of_island(k);

        % -------- 5.1 原始负荷 --------
        Pd_org = Pd_full_kW(S,t);
        Qd_org = Qd_full_kVar(S,t);
        Pd_serv = Pd_org;
        Shed_local = zeros(size(S));

        % -------- 5.2 岛内可用风光 --------
        Pwt_local = zeros(size(S));
        Ppv_local = zeros(size(S));
        for ii = 1:numel(S)
            bus = S(ii);
            if bus == 1,  Pwt_local(ii) = WT1_av_kW(t); end
            if bus == 15, Pwt_local(ii) = WT2_av_kW(t); end
            if bus == 21, Ppv_local(ii) = PV1_av_kW(t); end
            if bus == 26, Ppv_local(ii) = PV2_av_kW(t); end
        end

        % -------- 5.3 电锅炉需求，仅在节点19所在孤岛生效 --------
        PEB_local = zeros(size(S));
        if any(S == EB_nodes)
            PEB_local(S == EB_nodes) = P_EB_req;
        end

        % -------- 5.4 先计算净需求 --------
        P_load_total = sum(Pd_serv);
        P_eb_total   = sum(PEB_local);
        P_ren_avail  = sum(Pwt_local) + sum(Ppv_local);

        Pch_local  = zeros(size(S));
        Pdis_local = zeros(size(S));
        Pfc_local  = zeros(size(S));
        Pel_local  = zeros(size(S));
        Pdg_local  = zeros(size(S));

        demand_now = P_load_total + P_eb_total;

        if P_ren_avail >= demand_now
            % ========== 场景A：风光富余，优先给储能充电和电解槽制氢，剩余弃风弃光 ==========
            surplus = P_ren_avail - demand_now;

            % 储能充电
            for bidx = 1:numel(BESS_nodes)
                busB = BESS_nodes(bidx);
                if ~any(S == busB), continue; end
                Pch_soc_max = max(0, (BESS_Emax_kWh(bidx) - E_state(bidx))/(eta_ch*dt_h));
                Pcmd = min([surplus, BESS_Pch_max_kW(bidx), Pch_soc_max]);
                Pch_local(S == busB) = Pcmd;
                E_state(bidx) = E_state(bidx) + eta_ch*Pcmd*dt_h;
                surplus = surplus - Pcmd;
            end

            % 电解槽耗电制氢
            for hidx = 1:numel(H_nodes)
                busH = H_nodes(hidx);
                if ~any(S == busH), continue; end
                Pel_soc_max = max(0, (Hmax_kWh - H_state(hidx))/(eta_el*dt_h));
                Pcmd = min([surplus, Pel_max_kW, Pel_soc_max]);
                Pel_local(S == busH) = Pcmd;
                H_state(hidx) = H_state(hidx) + eta_el*Pcmd*dt_h;
                surplus = surplus - Pcmd;
            end

            demand_now = demand_now + sum(Pch_local) + sum(Pel_local);
            P_ren_used = min(P_ren_avail, demand_now);

            % 按比例弃风弃光
            if P_ren_avail > 1e-9
                ren_scale = P_ren_used / P_ren_avail;
                Pwt_local = Pwt_local * ren_scale;
                Ppv_local = Ppv_local * ren_scale;
            end

        else
            % ========== 场景B：风光不足，按 储能 -> 燃料电池 -> 柴发 -> 降低电锅炉 -> 切负荷 补足 ==========
            deficit = demand_now - P_ren_avail;

            % 储能放电
            for bidx = 1:numel(BESS_nodes)
                busB = BESS_nodes(bidx);
                if ~any(S == busB), continue; end
                Pdis_soc_max = max(0, (E_state(bidx) - BESS_Emin_kWh(bidx))*eta_dis/dt_h);
                Pcmd = min([deficit, BESS_Pdis_max_kW(bidx), Pdis_soc_max]);
                Pdis_local(S == busB) = Pcmd;
                E_state(bidx) = E_state(bidx) - (Pcmd/eta_dis)*dt_h;
                deficit = deficit - Pcmd;
            end

            % 燃料电池发电
            for hidx = 1:numel(H_nodes)
                busH = H_nodes(hidx);
                if ~any(S == busH), continue; end
                Pfc_soc_max = max(0, (H_state(hidx) - Hmin_kWh)*eta_fc/dt_h);
                Pcmd = min([deficit, Pfc_max_kW, Pfc_soc_max]);
                Pfc_local(S == busH) = Pcmd;
                H_state(hidx) = H_state(hidx) - (Pcmd/eta_fc)*dt_h;
                deficit = deficit - Pcmd;
            end

            % 柴发发电
            for didx = 1:numel(DG_nodes)
                busD = DG_nodes(didx);
                if ~any(S == busD), continue; end
                Pcmd = min(deficit, DG_Pmax_kW);
                Pcmd = max(Pcmd, DG_Pmin_kW);
                Pdg_local(S == busD) = Pcmd;
                deficit = deficit - Pcmd;
            end

            % 如果仍不足，先降低电锅炉耗电
            if deficit > 1e-9 && sum(PEB_local) > 1e-9
                reduce_EB = min(deficit, sum(PEB_local));
                PEB_local = PEB_local * max(0, (sum(PEB_local)-reduce_EB)/sum(PEB_local));
                deficit = deficit - reduce_EB;
            end

            % 如果仍不足，再按负荷等级切负荷
            if deficit > 1e-9
                [Pd_serv, Shed_local, remain_unserved] = shed_by_priority(S, Pd_org, deficit, CriticalBus, RelBus);
                if remain_unserved > 1e-6
                    warning('t=%d, island=%d 供能仍不足 %.4f kW，已触及全部负荷削减上限。', t, k, remain_unserved);
                end
            end
        end

        % -------- 5.5 回填设备和负荷结果 --------
        Pd_serv_v(S,t) = Pd_serv;
        Shed_v(S,t)    = Shed_local;
        P_wt_v(S,t)    = Pwt_local;
        P_pv_v(S,t)    = Ppv_local;
        P_EB_v(S,t)    = PEB_local;
        P_ch_v(S,t)    = Pch_local;
        P_dis_v(S,t)   = Pdis_local;
        Pel_v(S,t)     = Pel_local;
        Pfc_v(S,t)     = Pfc_local;
        P_dg_v(S,t)    = Pdg_local;

        % -------- 5.6 构造 MATPOWER 潮流模型 --------
        bus_sub = zeros(numel(S), 13);
        bus_sub(:,BUS_I) = S(:);
        bus_sub(:,BUS_TYPE) = 1;
        bus_sub(:,BASE_KV)  = baseKV_kV;
        bus_sub(:,VM) = 1;
        bus_sub(:,VA) = 0;
        bus_sub(:,VMAX) = 1.05;
        bus_sub(:,VMIN) = 0.95;
        bus_sub(bus_sub(:,BUS_I)==slack_bus, BUS_TYPE) = 3;

        % 负荷 = 实供电负荷 + 电锅炉 + 电解槽 + 储能充电
        P_load_pf = Pd_serv + PEB_local + Pel_local + Pch_local;
        Q_load_pf = Qd_org .* (Pd_serv ./ max(Pd_org,1e-9));   % 只对原电负荷配无功，设备耗电视为单位功率因数
        bus_sub(:,PD) = P_load_pf/1000;
        bus_sub(:,QD) = Q_load_pf/1000;

        idx_br = find(ismember(line(:,1),S) & ismember(line(:,2),S));
        branch_sub = zeros(numel(idx_br), 13);
        branch_sub(:,F_BUS) = line(idx_br,1);
        branch_sub(:,T_BUS) = line(idx_br,2);
        branch_sub(:,BR_R) = r_pu(idx_br);
        branch_sub(:,BR_X) = x_pu(idx_br);
        branch_sub(:,BR_B) = 0;
        branch_sub(:,RATE_A) = rateA_MVA(idx_br);
        branch_sub(:,RATE_B) = rateA_MVA(idx_br);
        branch_sub(:,RATE_C) = rateA_MVA(idx_br);
        branch_sub(:,BR_STATUS) = 1;

        % 发电 = 风电 + 光伏 + 柴发 + 储能放电 + 燃料电池
        Pg_bus = Pwt_local + Ppv_local + Pdg_local + Pdis_local + Pfc_local;

        gen_list = [];
        for ii = 1:numel(S)
            bus = S(ii);
            Pg_kW = Pg_bus(ii);
            if bus == slack_bus || abs(Pg_kW) > 1e-9
                g = zeros(1,10);
                g(GEN_BUS) = bus;
                g(PG) = Pg_kW/1000;
                g(QG) = 0;
                g(QMAX) = 1;
                g(QMIN) = -1;
                g(VG) = 1;
                g(MBASE) = baseMVA;
                g(GEN_STATUS) = 1;
                g(PMAX) = max(Pg_kW,0)/1000 + 1;
                g(PMIN) = 0;
                gen_list = [gen_list; g]; %#ok<AGROW>
            end
        end

        mpc.version = '2';
        mpc.baseMVA = baseMVA;
        mpc.bus = bus_sub;
        mpc.branch = branch_sub;
        mpc.gen = gen_list;

        res = runpf(mpc, mpopt);
        if ~res.success
            error('潮流不收敛：t=%d, island=%d, case=%s', t, k, case_name);
        end

        Vm_pu(res.bus(:,BUS_I),t) = res.bus(:,VM);
        PF_kW(idx_br,t)   = res.branch(:,PF_col)*1000;
        QF_kVar(idx_br,t) = res.branch(:,QF_col)*1000;
        PT_kW(idx_br,t)   = res.branch(:,PT_col)*1000;
        QT_kVar(idx_br,t) = res.branch(:,QT_col)*1000;
    end

    % -------- 5.7 更新温度、SOC和储氢轨迹 --------
    Q_EB_kWth_t = eta_EB * sum(P_EB_v(:,t));
    Q_DG_kWth_t = gamma_DG_heat * sum(P_dg_v(:,t));
    Q_heat_t = Q_EB_kWth_t + Q_DG_kWth_t;
    Tin_v(t+1) = a_T*Tin_v(t) + (1-a_T)*Tout_C(t) + b_T*Q_heat_t;
    Tin_v(t+1) = min(max(Tin_v(t+1), -50), 60);

    E_bess_v(BESS_nodes,t+1) = E_state;
    H_v(H_nodes,t+1) = H_state;
end
% ================== 用SOC轨迹统一储能充放电结果 ==================
dE_bess = diff(E_bess_v(BESS_nodes,:), 1, 2);

P_dis_from_SOC = max(-dE_bess * eta_dis / dt_h, 0);
P_ch_from_SOC  = max( dE_bess / (eta_ch * dt_h), 0);

P_dis_v(BESS_nodes,:) = P_dis_from_SOC;
P_ch_v(BESS_nodes,:)  = P_ch_from_SOC;
%% ============== 6) 统计输出 ==============
tt = 1:T;
loss_rate = sum(Shed_v,1) ./ sum(Pd_full_kW,1) * 100;

fprintf('\n=== 统一参数后的解列潮流计算结果：%s ===\n', case_name);
fprintf('Total load demand = %.2f kWh\n', sum(Pd_full_kW(:))*dt_h);
fprintf('Total served load = %.2f kWh\n', sum(Pd_serv_v(:))*dt_h);
fprintf('Total shed        = %.2f kWh\n', sum(Shed_v(:))*dt_h);
fprintf('DG total          = %.2f kWh\n', sum(P_dg_v(:))*dt_h);
fprintf('BESS net output   = %.2f kWh\n', sum(P_dis_v(:)-P_ch_v(:))*dt_h);
fprintf('FC generation     = %.2f kWh\n', sum(Pfc_v(:))*dt_h);
fprintf('Electrolyzer cons = %.2f kWh\n', sum(Pel_v(:))*dt_h);
fprintf('EB consumption    = %.2f kWh\n', sum(P_EB_v(:))*dt_h);
fprintf('Max shed rate     = %.2f %%\n', max(loss_rate));

%% ============== 7) 电压波动图 ==============
figure('Color','w','Position',[160 100 1050 500]);
plot(tt, Vm_pu(1:nb,:)', 'LineWidth', 0.55, 'Color', [0.72 0.72 0.72]); hold on;
plot(tt, Vm_pu(focus_buses,:)', 'LineWidth', 2.0);
yline(0.95,'--','0.95 p.u.','LabelHorizontalAlignment','left');
yline(1.05,'--','1.05 p.u.','LabelHorizontalAlignment','left');
grid on; box on;
xlabel('Time period (h)','FontName','Times New Roman','FontSize',12);
ylabel('Voltage magnitude (p.u.)','FontName','Times New Roman','FontSize',12);
title(['Voltage Profiles after Islanding  (', case_name, ')'], 'FontName','Times New Roman','FontSize',13,'FontWeight','bold');
legend("bus"+string(focus_buses),'Location','best');
set(gca,'FontName','Times New Roman','FontSize',11,'LineWidth',1.0,'XLim',[1 T]);

%% ============== 8) 重点节点电压图 ==============
figure('Color','w','Position',[180 120 900 420]);
plot(tt, Vm_pu(focus_buses,:)', 'LineWidth', 1.8); hold on;
yline(0.95,'--'); yline(1.05,'--');
grid on; box on;
xlabel('Time period (h)','FontName','Times New Roman','FontSize',12);
ylabel('Voltage magnitude (p.u.)','FontName','Times New Roman','FontSize',12);
title(['Focused Bus Voltage Profiles  (', case_name, ')'], 'FontName','Times New Roman','FontSize',13,'FontWeight','bold');
legend("bus"+string(focus_buses),'Location','best');
set(gca,'FontName','Times New Roman','FontSize',11,'LineWidth',1.0,'XLim',[1 T]);

%% ============== 9) 多能源设备出力 + 失负荷率图 ==============
% 向前推 3 个时刻，并在 t=1 标注“极端事件到来”
% 横坐标：t = -2, -1, 0, 1, 2, ..., 24

% ========= 1) 各类设备功率 =========
DG_total = sum(P_dg_v, 1);       % 柴发发电
FC_total = sum(Pfc_v, 1);        % 燃料电池发电

EB_total = sum(P_EB_v, 1);       % 电锅炉耗电
EL_total = sum(Pel_v, 1);        % 电解槽耗电

% ========= 2) 从 SOC 反推储能真实充放电 =========
% 注意：这里只画与 SOC 一致的储能功率，不再直接使用原始 P_dis_v / P_ch_v
dE_bess = diff(E_bess_v(BESS_nodes,:), 1, 2);   % 2 × T

P_dis_from_SOC = max(-dE_bess * eta_dis / dt_h, 0);
P_ch_from_SOC  = max( dE_bess / (eta_ch * dt_h), 0);

BESS_dis_total = sum(P_dis_from_SOC, 1);
BESS_ch_total  = sum(P_ch_from_SOC, 1);

% ========= 3) 原24小时失负荷率 =========
loss_rate = sum(Shed_v,1) ./ sum(Pd_full_kW,1) * 100;

% ========= 4) 极端事件到来前3小时的常数数据 =========
% 下面三个数依次对应 t = -2, -1, 0
% 你后续只需要改这里即可

DG_pre       = [50, 50, 50];      % 柴发功率，kW
FC_pre       = [0,  0,  0];       % 燃料电池发电，kW
BESS_dis_pre = [0,  0,  0];       % 储能放电，kW

EB_pre       = [80, 80, 80];      % 电锅炉耗电，kW
EL_pre       = [0,  0,  0];       % 电解槽耗电，kW
BESS_ch_pre  = [0,  0,  0];       % 储能充电，kW

loss_pre     = [0,  0,  0];       % 失负荷率，%

% ========= 5) 拼接扩展后的时间轴和数据 =========
tt_ext = [-2, -1, 0, 1:T];

DG_total_ext       = [DG_pre,       DG_total];
FC_total_ext       = [FC_pre,       FC_total];
BESS_dis_total_ext = [BESS_dis_pre, BESS_dis_total];

EB_total_ext       = [EB_pre,       EB_total];
EL_total_ext       = [EL_pre,       EL_total];
BESS_ch_total_ext  = [BESS_ch_pre,  BESS_ch_total];

loss_rate_ext      = [loss_pre,     loss_rate];

% ========= 6) 正负柱形图数据 =========
% 注意：stacked bar 的堆叠顺序由列顺序决定
% 正半轴中 DG 放第一列，因此柴发橙色在每个柱子的最底端
P_pos = [
    DG_total_ext(:), ...
    FC_total_ext(:), ...
    BESS_dis_total_ext(:)
];

% 负半轴：电锅炉、电解槽、储能充电
P_neg = -[
    EB_total_ext(:), ...
    EL_total_ext(:), ...
    BESS_ch_total_ext(:)
];

% ========= 7) 建图 =========
figure('Color','w','Position',[140 80 1200 560]);
hold on;

% 先计算统一 y 轴范围
ymax_pos = max(sum(P_pos,2));
ymax_neg = max(abs(sum(P_neg,2)));
ymax_all = max([ymax_pos, ymax_neg, 1]);

% 事件前背景区域：t=-2 到 t=0
patch([-2.5 0.5 0.5 -2.5], ...
      [-1.25*ymax_all -1.25*ymax_all 1.25*ymax_all 1.25*ymax_all], ...
      [0.92 0.92 0.92], ...
      'FaceAlpha',0.20, ...
      'EdgeColor','none', ...
      'HandleVisibility','off');

yyaxis left

% 正半轴堆叠柱：供能侧
b1 = bar(tt_ext, P_pos, 0.72, 'stacked', 'LineStyle','none');

% 负半轴堆叠柱：耗能侧
b2 = bar(tt_ext, P_neg, 0.72, 'stacked', 'LineStyle','none');

% ========= 8) 设置柱形图颜色 =========
% 正半轴：从下到上依次为 柴发、燃料电池、储能放电
b1(1).FaceColor = [0.83 0.33 0.00];   % 柴发
b1(2).FaceColor = [0.47 0.67 0.19];   % 燃料电池
b1(3).FaceColor = [0.00 0.45 0.74];   % 储能放电

% 负半轴：从接近0轴向下依次为 电锅炉、电解槽、储能充电
b2(1).FaceColor = [0.93 0.69 0.13];   % 电锅炉
b2(2).FaceColor = [0.49 0.18 0.56];   % 电解槽
b2(3).FaceColor = [0.30 0.75 0.93];   % 储能充电

for i = 1:numel(b1)
    b1(i).FaceAlpha = 0.88;
end
for i = 1:numel(b2)
    b2(i).FaceAlpha = 0.82;
end

ylabel('Power (kW)','FontName','Times New Roman','FontSize',12);
xlabel('Time period (h)','FontName','Times New Roman','FontSize',12);

yline(0,'k-','LineWidth',1.0);
ylim([-1.25*ymax_all, 1.25*ymax_all]);

% ========= 9) 标注极端事件到来 =========
xline(1, '--k', 'LineWidth', 1.6, 'HandleVisibility','off');

text(1.15, 1.08*ymax_all, '极端事件到来', ...
    'FontName','SimSun', ...
    'FontSize',12, ...
    'FontWeight','bold', ...
    'Color','k', ...
    'HorizontalAlignment','left', ...
    'VerticalAlignment','middle');

% ========= 10) 右轴：失负荷率 =========
yyaxis right

p1 = plot(tt_ext, loss_rate_ext, '-o', ...
    'LineWidth', 2.2, ...
    'MarkerSize', 5.5, ...
    'MarkerFaceColor','w');

ylabel('Load shedding rate (%)','FontName','Times New Roman','FontSize',12);

if max(loss_rate_ext) < 1
    ylim([0 1]);
else
    ylim([0 1.25*max(loss_rate_ext)]);
end

% ========= 11) 图形格式 =========
ax = gca;
ax.FontName = 'Times New Roman';
ax.FontSize = 11;
ax.LineWidth = 1.0;
ax.Box = 'on';
ax.XLim = [-2.5 T+0.7];

% 事件前3小时全部显示；事件后每2小时显示一个刻度
ax.XTick = [-2 -1 0 1:2:T];

ax.XGrid = 'on';
ax.YGrid = 'on';
ax.GridLineStyle = '--';
ax.GridAlpha = 0.25;

title(['Multi-energy Device Power and Load Shedding Rate  (', case_name, ')'], ...
    'FontName','Times New Roman', ...
    'FontSize',13, ...
    'FontWeight','bold');

% ========= 12) 图例 =========
lgd = legend( ...
    [b1(1), b1(2), b1(3), b2(1), b2(2), b2(3), p1], ...
    {'Diesel generator', ...
     'Fuel cell', ...
     'BESS discharge', ...
     'Electric boiler', ...
     'Electrolyzer', ...
     'BESS charge', ...
     'Load shedding rate'}, ...
    'Location','southoutside', ...
    'Orientation','horizontal');

lgd.FontName = 'Times New Roman';
lgd.FontSize = 10;
lgd.Box = 'off';

% ========= 13) 可选导出高清图 =========
% exportgraphics(gcf, sprintf('multi_energy_power_shedding_%s_event.png', case_name), 'Resolution', 600);

%% ============== 10) SOC / 储氢 / 室温辅助图 ==============
figure('Color','w','Position',[180 120 900 650]);
subplot(3,1,1);
plot(0:T, E_bess_v(BESS_nodes,:)', 'LineWidth',1.8); grid on; box on;
ylabel('BESS energy (kWh)'); title('BESS Energy State');
legend('BESS-9','BESS-28','Location','best');

subplot(3,1,2);
plot(0:T, H_v(H_nodes,:)', 'LineWidth',1.8); grid on; box on;
ylabel('H tank (kWh-eq)'); title('Hydrogen Storage State');
legend('H-15','H-22','Location','best');

subplot(3,1,3);
plot(0:T, Tin_v, 'LineWidth',1.8); hold on;
plot(tt, Tout_C, 'LineWidth',1.3);
yline(Tmin_C,'--'); yline(Tmax_C,'--');
grid on; box on;
xlabel('Time period (h)'); ylabel('Temperature (°C)'); title('Indoor and Outdoor Temperature');
legend('Tin','Tout','Tmin','Tmax','Location','best');
set(findall(gcf,'-property','FontName'),'FontName','Times New Roman');

%% ============== 11) 支路潮流图 ==============
figure('Color','w','Position',[180 120 900 420]);
imagesc(1:T, 1:nl, PF_kW);
colorbar; grid on; box on;
xlabel('Time period (h)','FontName','Times New Roman','FontSize',12);
ylabel('Branch index','FontName','Times New Roman','FontSize',12);
title(['Branch Active Power Flow Heatmap  (', case_name, ')'], 'FontName','Times New Roman','FontSize',13,'FontWeight','bold');
set(gca,'FontName','Times New Roman','FontSize',11,'LineWidth',1.0);

% 可选导出高清图
% exportgraphics(gcf, sprintf('branch_flow_%s.png', case_name), 'Resolution', 600);

%% ============== 本脚本局部函数：按负荷等级切负荷 ==============
function [Pd_serv, Shed, remain] = shed_by_priority(S, Pd_org, shed_need, CriticalBus, RelBus)
    Pd_serv = Pd_org;
    Shed = zeros(size(Pd_org));
    remain = shed_need;

    % 先切非关键负荷：可切 100%
    isCritical = ismember(S, CriticalBus);
    isRel = ismember(S, RelBus);
    isNon = ~isCritical & ~isRel;

    classes = {isNon, isRel, isCritical};
    minServeFactor = [0, 0.5, 0];
    % 说明：最后一类 critical 正常不应切；但如果孤岛供能极端不足，为避免潮流模型不可行，保底允许切除。

    for c = 1:numel(classes)
        idx = classes{c};
        if remain <= 1e-9 || ~any(idx), continue; end

        lower = minServeFactor(c) * Pd_org(idx);
        max_shed = max(0, Pd_serv(idx) - lower);
        cap = sum(max_shed);

        if cap <= 1e-9
            continue;
        elseif remain <= cap
            ratio = remain / cap;
            shed_c = max_shed * ratio;
            Pd_serv(idx) = Pd_serv(idx) - shed_c;
            Shed(idx) = Shed(idx) + shed_c;
            remain = 0;
        else
            Pd_serv(idx) = Pd_serv(idx) - max_shed;
            Shed(idx) = Shed(idx) + max_shed;
            remain = remain - cap;
        end
    end
end
